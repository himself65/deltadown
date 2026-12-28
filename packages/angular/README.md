# @deltadown/angular

Draws Markdown that is still arriving, with Angular. What did not change is not touched.

```ts
import { Component, signal } from '@angular/core';
import { Markdown } from '@deltadown/angular';

@Component({
  selector: 'app-answer',
  imports: [Markdown],
  template: `<deltadown-markdown class="deltadown" [text]="answer()" [streaming]="streaming()" />`,
})
export class Answer {
  readonly answer = signal('');
  readonly streaming = signal(true);
}
```

Give it the complete text so far with every update. The text is drawn into the element `deltadown-markdown`, which has `display: block`. It works without zone.js.

For the styles, give the element the class `deltadown` and add this to the global styles of your application. Without them the output is plain elements.

```css
@import '@deltadown/angular/styles.css';
```

It needs Angular 22 or later. Install it with `deltadown` and Marked 18:

```sh
npm install marked@18 deltadown @deltadown/angular
```

Marked 18.4.3 and 18.4.4 are fast. With any other Marked 18 the result is the same, but every update reads the complete text again. In development a message on the console says so. To notice it when Marked is updated, add this to your tests:

```js
import { createIncrementalLexer } from 'deltadown';

test('Marked is a version that deltadown reads incrementally', () => {
  expect(createIncrementalLexer().incremental).toBe(true);
});
```

## Inputs

| Input | What it does |
| --- | --- |
| `text` | The complete text so far. Required |
| `streaming` | `true` by default. Pass `false` with the last text: a `**` that was never closed is shown as it is |
| `tags` | Angular components for your own tags, by tag name |
| `pendingTags` | Draws a tag while its opening tag is still arriving, with `pending`. Off by default |
| `components` | Names of other elements in place of the plain ones, by name. Also `codeBlock` and `math`, which are Angular components |
| `part` | A function that finds a component for any part. For `undefined`, the part is drawn as usual |
| `options` | The grammar, as for `createIncrementalLexer` |
| `html` | Pass `html` from this package to draw the HTML in the text, without anything that can run |
| `id` | The start of the ids of footnotes, if a page has more than one text |

Objects can be written in place in the template. New objects with the same entries do not draw anything again. Other entries draw the whole text again.

## Components

```ts
@Component({
  selector: 'stock-price',
  template: `{{ text() }} {{ done() ? '' : '...' }}`,
})
export class StockPrice {
  readonly text = input.required<string>();
  readonly done = input.required<boolean>();
}

@Component({
  selector: 'app-answer',
  imports: [Markdown],
  template: `
    <deltadown-markdown
      [text]="answer()"
      [options]="{ tags: { reference: { attributes: ['url'] } } }"
      [tags]="{ stock: StockPrice, reference: Source }"
      [components]="{ codeBlock: CodeView, img: 'img' }"
    />
  `,
})
export class Answer {
  readonly answer = signal('');
  protected readonly StockPrice = StockPrice;
  protected readonly Source = Source;
  protected readonly CodeView = CodeView;
}
```

| Component | Inputs |
| --- | --- |
| In `tags` | `name`, `text`, `attributes`, `done` |
| `codeBlock` | `code`, `language`, `meta`, `done` |
| `math`, with `options.math` | `text`, `display`, `done` |

Declare only the inputs that you need. They are set when their value changes. `done` is `false` until the end of the part has arrived. A component can inject what the elements around the text provide, and it is destroyed when its part leaves the page.

Check addresses before you use them: they come from the model.

## Any other part

`part` gets the content itself, at any depth. This draws quotes as notes:

```ts
import { Component, computed, input } from '@angular/core';
import { type DrawPart, type Part, Parts } from '@deltadown/angular';

@Component({
  selector: 'app-note',
  imports: [Parts],
  template: `<aside><deltadown-parts [parts]="inside()" /></aside>`,
})
export class Note {
  readonly part = input.required<Part>();
  protected readonly inside = computed(() => {
    const part = this.part();
    return part.kind === 'text' ? [] : part.children;
  });
}

// <deltadown-markdown [text]="text()" [part]="part" />
export const part: DrawPart = (part) =>
  part.kind === 'element' && part.name === 'blockquote' ? Note : undefined;
```

For `undefined` the part is drawn as usual, and for `null` not at all. [More about `part`](https://deltadown.dev/en/docs/frameworks/#part)

## On the server

The text and your components are also drawn by `@angular/platform-server`. With hydration, Angular does not reuse what is inside `deltadown-markdown`: the component sets `ngSkipHydration` itself, and the browser draws the text again when the application starts. Your components in the text start again too.

## What it leaves out

- Links with a protocol other than `http`, `https`, `mailto` and `tel` are shown as text.
- Pictures are shown as their text until you pass `[components]="{ img: 'img' }"`. The address of a picture can carry what the model knows to any server.
- HTML in the text is shown as text, except for `<br>`, until you pass `html`.
- An Angular component in place of a plain element, such as `a`, is ignored. Only `codeBlock`, `math` and your tags can be components.

[MIT](LICENSE)
