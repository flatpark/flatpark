import { lookup } from 'node:dns';
import { request as httpRequest } from 'node:http';
import { request as httpsRequest } from 'node:https';
import { BlockList, isIP } from 'node:net';
import { Readable } from 'node:stream';

const nonPublicV4 = new BlockList();
for (const [address, bits] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8],
  ['168.63.129.16', 32], ['169.254.0.0', 16], ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.0.2.0', 24],
  ['192.88.99.0', 24], ['192.168.0.0', 16], ['198.18.0.0', 15], ['198.51.100.0', 24],
  ['203.0.113.0', 24], ['224.0.0.0', 3],
]) nonPublicV4.addSubnet(address, bits);
const nonPublicV6 = new BlockList();
for (const [address, bits] of [
  ['::', 3], ['4000::', 2], ['8000::', 1], ['2001::', 23],
  ['2001:db8::', 32], ['2002::', 16], ['3fff::', 20],
]) nonPublicV6.addSubnet(address, bits, 'ipv6');

const blocked = (message = 'non-public HTTP destination') =>
  Object.assign(new Error(message), { code: 'ERR_NON_PUBLIC_URL' });
const isPublic = (address, family) => family === 6
  ? !nonPublicV6.check(address, 'ipv6')
  : !nonPublicV4.check(address, 'ipv4');
const redirects = new Set([301, 302, 303, 307, 308]);

export function publicUrl(input, { httpsOnly = false } = {}) {
  let url;
  try { url = new URL(input); }
  catch { throw blocked('invalid HTTP(S) URL'); }
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) {
    throw blocked('expected an HTTP(S) URL without credentials');
  }
  if (httpsOnly && url.protocol !== 'https:') throw blocked('expected HTTPS');
  const host = url.hostname.replace(/^\[|\]$/g, '');
  const family = isIP(host);
  if (family && !isPublic(host, family)) throw blocked();
  return url;
}

// DNS runs in the socket lookup, so the connection uses a checked address
// without resolving the hostname again. TLS still verifies the original host.
function publicLookup(host, options, callback) {
  lookup(host, { ...options, all: true }, (error, records) => {
    if (error) return callback(error);
    const addresses = records.filter(({ address, family }) => isPublic(address, family));
    if (!addresses.length) return callback(blocked());
    if (options.all) return callback(null, addresses);
    callback(null, addresses[0].address, addresses[0].family);
  });
}

// For unauthenticated GET/HEAD requests to URLs from upstream. Check each
// redirect separately and keep the original deadline through the response body.
export async function fetchPublic(input, { method = 'GET', signal, httpsOnly = false, rangeEnd } = {}) {
  let url = publicUrl(input, { httpsOnly });
  const headers = { 'user-agent': 'FlatPark', 'accept-encoding': 'identity' };
  if (rangeEnd !== undefined) {
    if (!Number.isSafeInteger(rangeEnd) || rangeEnd < 0) throw new RangeError('invalid range end');
    headers.range = `bytes=0-${rangeEnd}`;
  }
  for (let hop = 0; hop <= 20; hop++) {
    const response = await new Promise((resolve, reject) => {
      const request = url.protocol === 'https:' ? httpsRequest : httpRequest;
      // Use a direct connection and never let callers forward credentials.
      const req = request(url, {
        method, signal, lookup: publicLookup, agent: false,
        headers,
      }, resolve);
      req.once('error', reject);
      req.end();
    });
    const status = response.statusCode;
    if (redirects.has(status) && response.headers.location) {
      response.destroy();
      url = publicUrl(URL.parse(response.headers.location, url), { httpsOnly });
      continue;
    }
    const noBody = method === 'HEAD' || [204, 205, 304].includes(status);
    if (noBody) response.resume();
    const result = new Response(noBody ? null : Readable.toWeb(response), {
      status,
      headers: response.headers,
    });
    Object.defineProperty(result, 'url', { value: url.href });
    return result;
  }
  throw new Error('too many HTTP redirects');
}
