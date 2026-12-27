import Markdown from 'markdown-to-jsx/react';

const options = { optimizeForStreaming: true };

export default ({ text }) => <Markdown options={options}>{text}</Markdown>;
