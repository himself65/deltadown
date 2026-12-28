import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { ImageResponse } from 'next/og';
import { pick } from './i18n';
import type { SitePage } from './pages';
import { tagline } from './seo';
import { packageName, site } from './shared';

// The images are drawn without a browser: only inline styles, and fonts as woff.
const ink = '#17181b';
const gray = '#5b5d66';
const paper = '#fcfcfd';
const yellow = '#ffb928';

const files = join(process.cwd(), '../../node_modules/@fontsource');
const font = (name: string, file: string, weight: 400 | 600 | 700) => ({
  name,
  weight,
  data: readFileSync(join(files, `${file}-${String(weight)}-normal.woff`)),
});
const chinese = 'noto-sans-sc/files/noto-sans-sc-chinese-simplified';
const fonts = [
  font('Geist', 'geist/files/geist-latin', 400),
  font('Geist', 'geist/files/geist-latin', 600),
  font('Geist', 'geist/files/geist-latin', 700),
  font('Noto Sans SC', chinese, 400),
  font('Noto Sans SC', chinese, 600),
];

const draw = (background: string, children: React.ReactNode) =>
  new ImageResponse(
    <div style={{ position: 'relative', display: 'flex', width: '100%', height: '100%', overflow: 'hidden', background, color: ink, fontFamily: 'Geist, Noto Sans SC' }}>
      {children}
    </div>,
    { width: 1200, height: 630, fonts },
  );

const Mark = ({ size, slash, top, left }: { size: number; slash: string; top: number; left: number }) => (
  <svg viewBox="0 0 64 64" width={size} height={size} style={{ position: 'absolute', top, left }}>
    <path fill={ink} d="M2 6H41.22L21.61 39.96Z" />
    <path fill={slash} d="M47.57 6H62L32 57.96L24.78 45.46Z" />
  </svg>
);

/** The first page: the name stands on its line, as at the end of that page. */
export function homeImage(locale: string) {
  // Some apps write the title over the lower left corner, so nothing is there.
  const line = 540;
  const size = 242;
  return draw(
    yellow,
    <>
      <div style={{ position: 'absolute', left: 48, top: 40, display: 'flex', flexDirection: 'column', fontSize: 68, fontWeight: 600, lineHeight: 1.14, letterSpacing: locale === 'zh' ? 0 : -2.4 }}>
        {pick(locale, tagline).map((text) => <span key={text}>{text}</span>)}
      </div>
      <Mark size={88} slash="#fff" top={40} left={1068} />
      <div style={{ position: 'absolute', left: 42, top: line - 0.855 * size, fontSize: size, fontWeight: 700, lineHeight: 1, letterSpacing: -0.065 * size }}>
        {packageName}
      </div>
      <div style={{ position: 'absolute', left: 0, top: line, width: 1200, height: 6, background: '#fff' }} />
      <div style={{ position: 'absolute', left: 0, top: 568, width: 1152, display: 'flex', justifyContent: 'flex-end', fontSize: 30, fontWeight: 600, letterSpacing: -0.6 }}>{new URL(site).host}</div>
    </>,
  );
}

/** All other pages: their title and description beside the logo. */
export function pageImage({ lang, path, title, description }: SitePage) {
  const section = path.startsWith('docs') ? pick(lang, { en: 'Docs', zh: '文档' }) : '';
  const width = (text: string) => text.length + 0.8 * (text.match(/[\u2e80-\uffff]/g) ?? []).length;
  const longest = Math.max(...title.split(' ').map(width));
  const size = longest > 16 ? 66 : width(title) > 17 ? 76 : longest > 12 || width(title) > 14 ? 84 : 104;
  return draw(
    paper,
    <>
      <Mark size={700} slash={yellow} top={-30} left={690} />
      <div style={{ position: 'absolute', left: 48, top: 44, display: 'flex', gap: 10, fontSize: 34, letterSpacing: -1 }}>
        <span style={{ fontWeight: 600 }}>{packageName}</span>
        <span style={{ color: gray }}>{section}</span>
      </div>
      <div style={{ position: 'absolute', left: 48, bottom: 92, width: 840, display: 'flex', flexDirection: 'column', gap: 22 }}>
        {/* Chinese has no weight of 700 here and takes the closest one. */}
        <div style={{ fontSize: size, fontWeight: 700, lineHeight: 1.05, textWrap: 'balance', letterSpacing: /[\u2e80-\uffff]/.test(title) ? 0 : -0.05 * size }}>{title}</div>
        <div style={{ width: 760, fontSize: 32, lineHeight: 1.4, textWrap: 'balance', color: gray }}>{description}</div>
      </div>
    </>,
  );
}
