import { join } from 'node:path';
import { createMDX } from 'fumadocs-mdx/next';

/** @type {import('next').NextConfig} */
const config = {
  output: 'export',
  // en/docs/index.html works on every static host, en/docs.html does not.
  trailingSlash: true,
  basePath: process.env.NEXT_PUBLIC_BASE_PATH,
  reactStrictMode: true,
  images: { unoptimized: true },
  serverExternalPackages: ['typescript'],
  turbopack: { root: join(import.meta.dirname, '../..') },
  experimental: { globalNotFound: true, agentUpgrade: false },
  agentRules: false,
};

export default createMDX()(config);
