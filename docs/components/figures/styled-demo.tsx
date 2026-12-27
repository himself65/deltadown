import { sample } from '@/lib/samples';
import { StyledDemoLoader } from './styled-demo-loader';

export const StyledDemo = ({ locale }: { locale: string }) => (
  <StyledDemoLoader locale={locale} text={sample('styled', locale)} />
);
