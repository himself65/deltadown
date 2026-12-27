import type { Metadata } from 'next';
import { basePath, packageName } from '@/lib/shared';

export const metadata: Metadata = { title: packageName };

// A static site has no server that could pick the language.
const choose = `location.replace(${JSON.stringify(basePath)} + (/^zh/i.test(
  (navigator.languages || []).find(function (name) { return /^(en|zh)/i.test(name) }) || '') ? '/zh/' : '/en/'))`;

export default function Page() {
  return (
    <>
      <script dangerouslySetInnerHTML={{ __html: choose }} />
      <noscript>
        <a href={`${basePath}/en/`}>English</a> <a href={`${basePath}/zh/`}>简体中文</a>
      </noscript>
    </>
  );
}
