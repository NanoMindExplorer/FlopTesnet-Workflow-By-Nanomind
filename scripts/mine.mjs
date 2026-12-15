import { ApiPromise, WsProvider } from '@polkadot/api';
const api = await ApiPromise.create({ provider: new WsProvider('wss://testnet.flop.network'), noInitWarn: true });
setTimeout(() => { console.error('HARD-EXIT'); process.exit(2); }, 280000).unref();
const me = '5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd';
const head = await api.rpc.chain.getFinalizedHead();
const at = await api.at(head);
let last = null, total = 0, n = 0;
for (let page = 0; page < 20; page++) {
  const keys = await at.query.computeChannel.channels.keysPaged({ args: [], pageSize: 500, after: last });
  if (keys.length === 0) break;
  last = keys[keys.length - 1];
  total += keys.length;
  for (const k of keys) {
    const q = await at.query.computeChannel.channels(k);
    if (q.isNone) continue;
    const o = q.unwrap().toHuman();
    if (!JSON.stringify(o).includes(me)) continue;
    n++;
    console.log('MINE key=', k.toHex(), 'state:', JSON.stringify(o.state), 'escrow:', o.escrow);
  }
}
console.log('scanned-total:', total, 'mine:', n);
process.exit(0);
