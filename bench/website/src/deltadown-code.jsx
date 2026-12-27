import { createHighlight } from '@deltadown/react/code';
import { StyledMarkdown } from '@deltadown/react/ui';
import typescript from 'shiki/langs/typescript.mjs';
import dark from 'shiki/themes/github-dark.mjs';
import light from 'shiki/themes/github-light.mjs';

const highlight = createHighlight({
  themes: { light, dark },
  languages: { ts: typescript },
});

export default ({ text }) => (
  <StyledMarkdown streaming highlight={highlight}>
    {text}
  </StyledMarkdown>
);
