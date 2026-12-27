import * as Twoslash from 'fumadocs-twoslash/ui';
import { Tab, Tabs } from 'fumadocs-ui/components/tabs';
import defaultMdxComponents from 'fumadocs-ui/mdx';
import type { MDXComponents } from 'mdx/types';
import { Curtain } from './figures/curtain';
import { Engines } from './figures/engines';
import { Growth } from './figures/growth';
import { Lab } from './figures/lab';
import { Race } from './figures/race';
import { StyledDemo } from './figures/styled-demo';
import { ColorTime, Ms, ParserTable, ReactTable, Size, SizeTable, StaysTable } from './figures/tables';
import { Callout } from './note';
import { Released, Unreleased } from './release';

export function getMDXComponents(components?: MDXComponents) {
  return {
    ...defaultMdxComponents,
    ...Twoslash,
    Callout,
    ColorTime,
    Curtain,
    Engines,
    Growth,
    Lab,
    Ms,
    ParserTable,
    Race,
    ReactTable,
    Released,
    Size,
    SizeTable,
    StaysTable,
    StyledDemo,
    Tab,
    Tabs,
    Unreleased,
    ...components,
  } satisfies MDXComponents;
}

export const useMDXComponents = getMDXComponents;

declare global {
  type MDXProvidedComponents = ReturnType<typeof getMDXComponents>;
}
