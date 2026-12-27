import { Markdown } from '@deltadown/solid';
import '@deltadown/solid/styles.css';

export function Answer(props: { text: string; streaming: boolean }) {
  return (
    <div class="deltadown">
      <Markdown text={props.text} streaming={props.streaming} />
    </div>
  );
}
