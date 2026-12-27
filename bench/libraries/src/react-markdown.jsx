import Markdown from 'react-markdown';
import remarkGfm from 'remark-gfm';

const plugins = [remarkGfm];

export default ({ text }) => <Markdown remarkPlugins={plugins}>{text}</Markdown>;
