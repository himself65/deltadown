import { Markdown } from '@deltadown/react-native';

export function Answer({ text, streaming }: { text: string; streaming: boolean }) {
  return <Markdown streaming={streaming}>{text}</Markdown>;
}
