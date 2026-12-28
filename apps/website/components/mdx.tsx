import * as Twoslash from 'fumadocs-twoslash/ui';
import { Tab, Tabs } from 'fumadocs-ui/components/tabs';
import defaultMdxComponents from 'fumadocs-ui/mdx';
import type { MDXComponents } from 'mdx/types';
import { Engines } from './figures/engines';
import { Growth } from './figures/growth';
import { Lab } from './figures/lab';
import { Race } from './figures/race';
import { StyledDemo } from './figures/styled-demo';
import { ColorTime, MemoryTable, Ms, ParserTable, ReactTable, Size, SizeTable, StaysTable } from './figures/tables';
import { TokenDemo } from './figures/token-demo';
import { Callout } from './note';

export function getMDXComponents(components?: MDXComponents) {
  return {
    ...defaultMdxComponents,
    ...Twoslash,
    Callout,
    ColorTime,
    Engines,
    Growth,
    Lab,
    MemoryTable,
    Ms,
    ParserTable,
    Race,
    ReactTable,
    Size,
    SizeTable,
    StaysTable,
    StyledDemo,
    Tab,
    Tabs,
    TokenDemo,
    ...components,
  } satisfies MDXComponents;
}

export const useMDXComponents = getMDXComponents;

declare global {
  type MDXProvidedComponents = ReturnType<typeof getMDXComponents>;
}
