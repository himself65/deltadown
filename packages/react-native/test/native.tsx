// The part of React Native that the package uses, drawn as elements of a page. `rn-text` and
// `rn-view` keep what matters on a device: where text and views are.
import { createElement, type ReactNode } from 'react';

type Style = Record<string, unknown>;
type Styles = Style | false | '' | null | undefined | Styles[];

function flatten(style: Styles): Style {
  if (!style) return {};
  if (!Array.isArray(style)) return style;
  return style.reduce<Style>((all, one) => ({ ...all, ...flatten(one) }), {});
}

interface Props {
  children?: ReactNode;
  style?: unknown;
  onPress?: ((event: never) => unknown) | undefined;
  accessibilityRole?: string;
  accessibilityState?: { checked?: boolean };
  selectable?: boolean;
}

const host = (name: string) =>
  function Host({ children, style, onPress, ...props }: Props) {
    return createElement(
      name,
      {
        // Without a default, an element that loses its role gets the role "undefined".
        role: props.accessibilityRole ?? '',
        'aria-checked': props.accessibilityState && String(props.accessibilityState.checked),
        'data-style': JSON.stringify(flatten(style as Styles)),
        'data-selectable': props.selectable && 'true',
        onClick: onPress,
      },
      children,
    );
  };

export const Text = host('rn-text');
export const View = host('rn-view');
export const ScrollView = host('rn-scroll');

export const system: { scheme: 'light' | 'dark'; opened: string[] } = {
  scheme: 'light',
  opened: [],
};
// oxlint-disable-next-line @eslint-react/no-unnecessary-use-prefix -- The name in React Native.
export const useColorScheme = () => system.scheme;
export const Linking = {
  openURL: (url: string) => {
    system.opened.push(url);
    return Promise.reject(new Error('No app for this address'));
  },
};
export const Platform = { select: <T,>(values: { ios?: T; default: T }) => values.default };
