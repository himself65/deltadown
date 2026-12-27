import {
  ChangeDetectionStrategy,
  Component,
  Injectable,
  inject,
  input,
  type OnChanges,
  type OnDestroy,
  type SimpleChanges,
  signal,
} from '@angular/core';
import { Markdown } from '@deltadown/angular';

const changeDetection = ChangeDetectionStrategy.OnPush;

@Component({
  selector: 'b',
  template: '{{ text() }}',
  host: { '[attr.data-done]': 'done()' },
  changeDetection,
})
export class Stock {
  readonly text = input.required<string>();
  readonly done = input.required<boolean>();
}

@Component({
  selector: 'cite',
  template: '{{ text() }}',
  host: { '[title]': 'attributes()["url"]' },
  changeDetection,
})
export class Reference {
  readonly text = input.required<string>();
  readonly attributes = input.required<Record<string, string>>();
}

/** What happened to the components below. */
export const log: string[] = [];

@Component({
  selector: 'code-view',
  template: '{{ language() }}|{{ meta() }}|{{ code() }}|{{ done() }}',
  changeDetection,
})
export class CodeView implements OnChanges, OnDestroy {
  readonly code = input.required<string>();
  readonly language = input.required<string>();
  readonly meta = input.required<string>();
  readonly done = input.required<boolean>();

  ngOnChanges(changes: SimpleChanges) {
    log.push(Object.keys(changes).sort().join());
  }

  ngOnDestroy() {
    log.push('destroyed');
  }
}

@Component({
  selector: 'math-view',
  template: '{{ text() }}|{{ display() }}|{{ done() }}',
  changeDetection,
})
export class MathView {
  readonly text = input.required<string>();
  readonly display = input.required<boolean>();
  readonly done = input.required<boolean>();
}

@Component({
  selector: 'tag-view',
  template: '{{ name() }}',
  changeDetection,
})
export class TagView implements OnChanges {
  readonly name = input.required<string>();
  readonly attributes = input.required<Record<string, string>>();
  readonly text = input.required<string>();

  ngOnChanges(changes: SimpleChanges) {
    log.push(Object.keys(changes).sort().join());
  }
}

@Injectable()
export class Greeting {
  readonly text = signal('Hello');
}

/** Has no inputs. Finds what an element around the text provides, and has a state of its own. */
@Component({ selector: 'plain-view', template: '{{ greeting.text() }}', changeDetection })
export class Plain {
  readonly greeting = inject(Greeting);
}

/** Writes everything in place, as people do. */
@Component({
  selector: 'app-root',
  imports: [Markdown],
  providers: [Greeting],
  template: `
    <deltadown-markdown
      [text]="text()"
      [streaming]="false"
      [options]="{ tags: { reference: { attributes: ['url'] } }, footnotes: footnotes() }"
      [tags]="{ stock, reference, plain }"
      [components]="{ codeBlock, h1: 'h2' }"
    />
    {{ other() }}
  `,
  changeDetection,
})
export class App {
  readonly text = signal(
    '# Hi\n\nBuy <stock>A&B</stock> <plain>x</plain>\n\n```js\na < b\n```\n\n- <script>alert(1)</script>',
  );
  readonly footnotes = signal(false);
  readonly other = signal(0);
  readonly greeting = inject(Greeting);
  protected readonly stock = Stock;
  protected readonly reference = Reference;
  protected readonly plain = Plain;
  protected readonly codeBlock = CodeView;
}
