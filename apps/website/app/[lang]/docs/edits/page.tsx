import { redirect } from 'next/navigation';

/** This page is now a section of another one. The export writes a page that leads there. */
export default async function Page({ params }: PageProps<'/[lang]/docs/edits'>) {
  const { lang } = await params;
  redirect(`/${lang}/docs/concepts/#edits`);
}
