import type { Metadata } from 'next';
import { homeTitle, seo, summary } from '@/lib/seo';
import { basePath } from '@/lib/shared';

// Whoever shares the bare domain gets the preview of the English page.
const title = homeTitle('en');
export const metadata: Metadata = { title, ...seo('en', { title, description: summary.en }) };

// A static site has no server that could pick the language.
const choose = `location.replace(${JSON.stringify(basePath)} + (/^zh/i.test(
  (navigator.languages || []).find(function (name) { return /^(en|zh)/i.test(name) }) || '') ? '/zh/' : '/en/'))`;

export default function Page() {
  return (
    <>
      {/* oxlint-disable-next-line @eslint-react/dom-no-dangerously-set-innerhtml -- The script is written above. */}
      <script dangerouslySetInnerHTML={{ __html: choose }} />
      <noscript>
        <a href={`${basePath}/en/`}>English</a> <a href={`${basePath}/zh/`}>简体中文</a>
      </noscript>
    </>
  );
}
