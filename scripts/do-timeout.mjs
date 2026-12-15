// do-timeout.mjs — submit computeChannel.timeout(id) without any watch/subscription
// Usage: FLOP_KEY_PASSWORD=$(cat state/keystore.password) node do-timeout.mjs <CHANNEL_ID>
import { readFileSync } from 'fs';
import { ApiPromise, WsProvider, Keyring } from '@polkadot/api';
import { cryptoWaitReady } from '@polkadot/util-crypto';

const id = process.argv[2];
if (!id) { console.error('usage: node do-timeout.mjs <CHANNEL_ID>'); process.exit(1); }
await cryptoWaitReady();

const keystore = JSON.parse(readFileSync('/root/flop/keys/agent.json', 'utf8'));
const kr = new Keyring({ type: 'ed25519' });
const pair = kr.addFromJson(keystore);
pair.decodePkcs8(process.env.FLOP_KEY_PASSWORD);
console.log('signer:', pair.address);

const api = await ApiPromise.create({ provider: new WsProvider(process.env.FLOP_RPC || 'wss://testnet.flop.network'), noInitWarn: true });
await api.isReady;

const nonce = (await api.rpc.system.accountNextIndex(pair.address)).toNumber();
const tx = api.tx.computeChannel.timeout(id);
const info = await tx.paymentInfo(pair.address);
console.log('fee:', (Number(info.partialFee.toString()) / 1e18).toFixed(6), 'nonce:', nonce);

const { signature } = await tx.signAsync(pair, { nonce });
console.log('sig len:', signature.length);
const sub = await api.rpc.author.submitExtrinsic(tx.toHex());
console.log('submitted:', sub.toString());
await api.disconnect();
process.exit(0);
