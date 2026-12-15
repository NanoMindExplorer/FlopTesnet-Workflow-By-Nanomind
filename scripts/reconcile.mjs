import { WsProvider, ApiPromise } from '@polkadot/api';
const ADDR = process.argv[2];
const WS = process.env.FLOP_RPC || 'wss://testnet.flop.network';
const TMO = Number(process.env.FLOP_RPC_TIMEOUT_MS || 30000);
const api = await ApiPromise.create({
  provider: new WsProvider(WS, TMO, {}, false, 0, TMO),
  noInitWarn: true,
});
// hard safety: never hang the caller
setTimeout(() => { console.error('TIMEOUT'); process.exit(2); }, TMO + 5000).unref();
const h = (await api.rpc.chain.getHeader()).number.toString();
const sys = await api.query.system.account(ADDR);
const planck = BigInt(sys.data.free.toString());
const flop = Number(planck) / 1e18; // decimals 18
console.log('height:', h);
console.log('free_flop:', flop.toFixed(6));
console.log('nonce:', sys.nonce.toString());
process.exit(0);
