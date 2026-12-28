import { StyledMarkdown } from '@deltadown/react/ui';
import '@deltadown/react/styles.css';

type Props = { text: string; streaming: boolean };

export function Answer({ text, streaming }: Props) {
  return (
    <StyledMarkdown streaming={streaming}>
      {text}
    </StyledMarkdown>
  );
}
