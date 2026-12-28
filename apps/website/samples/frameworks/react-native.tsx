import { createIncrementalLexer } from 'deltadown';
import { closeOpen } from 'deltadown/view';
import { useMemo, useState } from 'react';
import { View } from 'react-native';
import { Block } from './Block';

export function Answer({ text }: { text: string }) {
  const [stream] = useState(() => createIncrementalLexer());
  const tokens = useMemo(
    () => closeOpen(stream.update(text)),
    [stream, text],
  );
  return (
    <View style={{ gap: 12 }}>
      {tokens.map((token, i) => <Block key={i} token={token} />)}
    </View>
  );
}
