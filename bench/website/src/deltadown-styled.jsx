// With all that Streamdown draws by default: buttons, line numbers, a dialog for links, HTML, notes.
import { html } from '@deltadown/react/html';
import { StyledMarkdown } from '@deltadown/react/ui';

const options = { footnotes: true };

export default ({ text }) => (
  <StyledMarkdown streaming images html={html} options={options}>
    {text}
  </StyledMarkdown>
);
