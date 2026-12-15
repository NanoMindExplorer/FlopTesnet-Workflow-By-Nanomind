// stuck-open.mjs — list OUR channels still Open (memory-light, direct id lookups from state file)
// usage: node stuck-open.mjs <ids-file>
import { readFileSync } from 'fs';
import { ApiPromise, WsProvider } from '@polkadot/api';
const file = process.argv[2];
const ids = readFileSync(file, 'utf8').split('\n').map(s => s.trim()).filter(s => s.startsWith('0x'));
if (!ids.length) { console.log('no-ids'); process.exit(0); }
const api = await ApiPromise.create({ provider: new WsProvider('wss://testnet.flop.network'), noInitWarn: true });
setTimeout(() => process.exit(2), 100000).unref();
const me = '5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd';
const at = await api.at(await api.rpc.chain.getFinalizedHead());
const still = [];
for (const id of ids.slice(-40)) {
  try {
    const q = await at.query.computeChannel.channels(id);
    if (q.isNone) continue;
    const o = q.unwrap();
    if ((o.agent || '').toString() !== me) continue;
    const st = o.state.type || '?';
    console.log(id, st);
    if (st === 'Open') still.push(id);
  } catch (e) { console.error(id.slice(0, 10), e.message.slice(0, 60)); }
}
console.log('STILL_OPEN ' + still.join(','));
process.exit(0);
