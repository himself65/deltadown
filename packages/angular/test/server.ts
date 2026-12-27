// Writes the page of the server to the output. It has a process of its own, because Angular has
// one kind of page for each process.
import '@angular/compiler';
import {
  type BootstrapContext,
  bootstrapApplication,
  provideClientHydration,
} from '@angular/platform-browser';
import { provideServerRendering, renderApplication } from '@angular/platform-server';
import { App } from './components.js';

const providers = [provideServerRendering(), provideClientHydration()];
const start = (context: BootstrapContext) => bootstrapApplication(App, { providers }, context);
const document = '<html><head></head><body><app-root></app-root></body></html>';
process.stdout.write(await renderApplication(start, { document }));
