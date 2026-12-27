import { must } from '@/lib/must';
import { docsLlms } from '@/lib/source';

export const revalidate = false;

export async function GET() {
  return must(await docsLlms.serve('/llms-full.txt', 'en'));
}
