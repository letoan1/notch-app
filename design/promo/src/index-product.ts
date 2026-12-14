// Entry riêng cho video ra mắt (nhịp 100 BPM): tempo100 phải nạp trước GuideCut.
// npx remotion render src/index-product.ts Product169 ../video/<tên>.mp4
import './tempo100';
import { registerRoot } from 'remotion';
import { ProductRoot } from './ProductRoot';

registerRoot(ProductRoot);
