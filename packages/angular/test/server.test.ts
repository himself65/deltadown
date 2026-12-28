import { execFileSync } from 'node:child_process';
import { bootstrapApplication, provideClientHydration } from '@angular/platform-browser';
import { expect, test, vi } from 'vitest';
import { App } from './components.js';

test('draws on the server, and again in the browser', async () => {
  const page = execFileSync(process.execPath, ['test/dist/server.js'], {
    encoding: 'utf8',
  });
  const body = /<body[^>]*>([\s\S]*)<\/body>/.exec(page)?.[1] ?? '';
  document.body.innerHTML = body;
  const query = () => document.querySelector('deltadown-markdown');
  const server = query();
  const drawn = server?.innerHTML.replace(/ ngh="\d+"/g, '');
  const heading = server?.querySelector('h2');
  expect(drawn).toBe(
    '<h2>Hi</h2><p>Buy <b data-done="true">A&amp;B</b> <plain-view>Hello</plain-view></p>' +
      '<code-view>js||a &lt; b|true</code-view>' +
      '<ul><li><p>&lt;script&gt;alert(1)&lt;/script&gt;</p></li></ul>' +
      '<aside><deltadown-parts ngskiphydration="true"><p><em>q</em></p></deltadown-parts></aside>',
  );

  const error = vi.spyOn(console, 'error');
  const app = await bootstrapApplication(App, { providers: [provideClientHydration()] });
  await app.whenStable();
  // Angular keeps its own element. What is in it is new.
  expect(query()).toBe(server);
  expect(server?.innerHTML).toBe(drawn);
  expect(server?.querySelector('h2')).not.toBe(heading);
  expect(error).not.toHaveBeenCalled();
  app.destroy();
});
