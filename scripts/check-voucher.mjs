import {ApiPromise, WsProvider} from '@polkadot/api';
const ADDR=process.argv[2];
setTimeout(()=>{console.error('timeout');process.exit(2)},40000);
const api=await ApiPromise.create({provider:new WsProvider('wss://testnet.flop.network')});
const head=await api.rpc.chain.getFinalizedHead();
const at=await api.at(head);
const r=await at.query.assets.account('0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee',ADDR);
console.log('voucher_balance:', r.isSome ? r.unwrap().balance.toString() : '0');
process.exit(0);
