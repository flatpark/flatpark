import { BlockList } from 'node:net';

// Permit IPv4 loopback fixtures while exercising the real HTTP transport.
const check = BlockList.prototype.check;
BlockList.prototype.check = function (address, type) {
  return address !== '127.0.0.1' && check.call(this, address, type);
};
