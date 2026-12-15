import { ApiPromise, WsProvider } from '@polkadot/api';
const api=await ApiPromise.create({provider:new WsProvider("wss://testnet.flop.network"),noInitWarn:true});
setTimeout(()=>process.exit(2),45000).unref();
const at=await api.at(await api.rpc.chain.getFinalizedHead());
const q=await at.query.assets.account("0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee","5C8fknp6GYtVLU91s2V8VrARCxHhvjPAgAakivMaSxK1Rzrd");
console.log("voucher:", q.isNone?"0":(Number(BigInt(q.unwrap().balance.toString()))/1e18).toFixed(2));
process.exit(0);
