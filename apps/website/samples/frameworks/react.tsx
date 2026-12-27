import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

export function Answer({ text, streaming }: { text: string; streaming: boolean }) {
  return <StyledMarkdown streaming={streaming}>{text}</StyledMarkdown>;
}
