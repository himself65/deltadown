'use client';
import { RootProvider, type RootProviderProps } from 'fumadocs-ui/provider/next';
import { Search } from './search';

export function Provider({ i18n, children }: Pick<RootProviderProps, 'i18n' | 'children'>) {
  return (
    <RootProvider i18n={i18n} search={{ SearchDialog: Search }} theme={{ hotKey: false }}>
      {children}
    </RootProvider>
  );
}
