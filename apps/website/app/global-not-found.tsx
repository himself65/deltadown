import type { Metadata } from 'next';
import { Mark } from '@/components/logo';
import { fonts } from '@/lib/fonts';
import { basePath } from '@/lib/shared';
import './global.css';

export const metadata: Metadata = { title: 'Not found' };

export default function NotFound() {
  return (
    <html lang="en" className={fonts}>
      <body className="grid min-h-screen place-content-center gap-6 px-6 font-sans">
        <Mark className="size-8" />
        <p className="text-lg">There is no page at this address.</p>
        <p lang="zh-CN" className="text-lg">这个地址没有页面。</p>
        <p className="flex gap-6 text-fd-muted-foreground">
          <a className="underline underline-offset-4" href={`${basePath}/en/docs/`}>Documentation</a>
          <a className="underline underline-offset-4" lang="zh-CN" href={`${basePath}/zh/docs/`}>文档</a>
        </p>
      </body>
    </html>
  );
}
