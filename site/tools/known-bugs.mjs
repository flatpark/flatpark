const tracker = 'https://github.com/flatpark/flatpark/issues';
const api = 'https://api.github.com/repos/flatpark/flatpark/issues';

// Share in-flight requests across apps. Preserve the tracker link when GitHub
// is unavailable. Omit references GitHub confirms are missing or are pull requests.
export function issueLookup(fetchIssue = fetch, token = process.env.GITHUB_TOKEN) {
  const issues = new Map();
  return (number) => {
    if (!issues.has(number)) issues.set(number, load(number));
    return issues.get(number);
  };

  async function load(number) {
    const issue = { number, url: `${tracker}/${number}` };
    try {
      const response = await fetchIssue(`${api}/${number}`, {
        headers: {
          Accept: 'application/vnd.github+json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        redirect: 'error',
        signal: AbortSignal.timeout(5000),
      });
      if (response.status === 404 || response.status === 410) {
        console.warn(`[enrich] FlatPark issue #${number}: HTTP ${response.status}, skipping reference`);
        return null;
      }
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const data = await response.json();
      if (data?.pull_request || (typeof data?.number === 'number' && data.number !== number)) {
        console.warn(`[enrich] FlatPark issue #${number}: response refers to a different record, skipping reference`);
        return null;
      }
      if (data?.number !== number || typeof data.title !== 'string' ||
          !data.title.trim() || !['open', 'closed'].includes(data.state)) {
        throw new Error('invalid issue response');
      }
      return { ...issue, title: data.title, state: data.state };
    } catch (e) {
      console.warn(`[enrich] FlatPark issue #${number}: ${e.message}`);
      return issue;
    }
  }
}
