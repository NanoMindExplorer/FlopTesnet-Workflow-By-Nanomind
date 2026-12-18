import { ApiPromise, WsProvider } from '@polkadot/api';
const api = await ApiPromise.create({ provider: new WsProvider('wss://testnet.flop.network'), noInitWarn: true });
const A = '5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd';
const v = await api.query.assets.account('0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee', A);
console.log('voucher_raw:', v.isNone ? '0' : v.unwrap().balance.toString());
const s = await api.query.system.account(A);
console.log('free_raw:', s.data.free.toString());
process.exit(0);
