import { code } from '@streamdown/code';
import { Streamdown } from 'streamdown';

const plugins = { code };

export default ({ text }) => <Streamdown plugins={plugins}>{text}</Streamdown>;
