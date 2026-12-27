// Without raw HTML, buttons and line numbers: the closest to what the others draw.
import { Streamdown } from 'streamdown/core';

export default ({ text }) => (
  <Streamdown controls={false} lineNumbers={false}>
    {text}
  </Streamdown>
);
