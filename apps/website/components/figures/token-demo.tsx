import '@deltadown/react/styles.css';
import { sample } from '@/lib/samples';
import { TokenDemoRun } from './token-demo-run';

export const TokenDemo = ({ locale }: { locale: string }) => (
  <TokenDemoRun locale={locale} text={sample('parts', locale)} />
);
