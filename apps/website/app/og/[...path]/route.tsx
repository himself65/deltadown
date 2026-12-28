import { i18n } from '@/lib/i18n';
import { homeImage, pageImage } from '@/lib/og';
import { pages } from '@/lib/pages';

export const revalidate = false;
export const dynamicParams = false;

/** The images that link previews show: `/og/en/home.png`, `/og/en/docs/react.png`. */
export async function GET(_req: Request, { params }: RouteContext<'/og/[...path]'>) {
  const [lang = '', ...rest] = (await params).path;
  const path = rest.join('/').replace(/\.png$/, '');
  if (path === 'home') return homeImage(lang);
  const page = pages().find((found) => found.lang === lang && found.path === path);
  return page ? pageImage(page) : new Response(null, { status: 404 });
}

export const generateStaticParams = () => [
  ...i18n.languages.map((lang) => ({ path: [lang, 'home.png'] })),
  ...pages().map(({ lang, path }) => ({ path: `${lang}/${path}.png`.split('/') })),
];
