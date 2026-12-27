// Node.js runs this file for `hydrate.test.ts`, with the files of Solid for the server.
import { renderToString } from '@solidjs/web';
import { createComponent } from 'solid-js';
import { Markdown, type MarkdownProps } from '../src/index.ts';

const props = JSON.parse(process.argv[2] ?? '') as MarkdownProps;
process.stdout.write(renderToString(() => createComponent(Markdown, props)));
