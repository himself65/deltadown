import {
  ChangeDetectionStrategy,
  Component,
  computed,
  Injectable,
  inject,
  input,
  type OnChanges,
  type OnDestroy,
  type SimpleChanges,
  signal,
  ViewEncapsulation,
} from '@angular/core';
import { type DrawPart, Markdown, type Part, Parts } from '@deltadown/angular';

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

/** For the boxes that can be closed. */
export const opened = signal(false);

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

@Component({
  selector: 'aside',
  imports: [Parts],
  template: '<deltadown-parts [parts]="inside()" />',
  changeDetection,
})
export class Box implements OnDestroy {
  readonly part = input.required<Part>();
  protected readonly inside = computed(() => {
    const part = this.part();
    return part.kind === 'text' ? [] : part.children;
  });

  ngOnDestroy() {
    log.push('box destroyed');
  }
}

/** Its content is in a shadow root. */
@Component({
  selector: 'shadow-box',
  imports: [Parts],
  encapsulation: ViewEncapsulation.ShadowDom,
  template: '<deltadown-parts [parts]="inside()" />',
  changeDetection,
})
export class ShadowBox {
  readonly part = input.required<Part>();
  protected readonly inside = computed(() => {
    const part = this.part();
    return part.kind === 'text' ? [] : part.children;
  });
}

@Component({
  selector: 'fold-card',
  template: '@if (open()) { <ng-content /> }',
  changeDetection,
})
export class Fold {
  readonly open = input.required<boolean>();
}

/** Its content is always there, but not on the page while it is closed. */
@Component({
  selector: 'fold-box',
  imports: [Parts, Fold],
  template: '<fold-card [open]="open()"><deltadown-parts [parts]="inside()" /></fold-card>',
  changeDetection,
})
export class FoldBox {
  readonly open = opened;
  readonly part = input.required<Part>();
  protected readonly inside = computed(() => {
    const part = this.part();
    return part.kind === 'text' ? [] : part.children;
  });
}

/** Has its content only while it is open. */
@Component({
  selector: 'if-box',
  imports: [Parts],
  template: '@if (open()) { <deltadown-parts [parts]="inside()" /> }',
  changeDetection,
})
export class IfBox {
  readonly open = opened;
  readonly part = input.required<Part>();
  protected readonly inside = computed(() => {
    const part = this.part();
    return part.kind === 'text' ? [] : part.children;
  });
}

@Component({ selector: 'live-tag', template: '{{ text() }}', changeDetection })
export class Live implements OnDestroy {
  readonly text = input.required<string>();

  ngOnDestroy() {
    log.push('live destroyed');
  }
}

@Component({ selector: 'mark', template: '{{ part().kind }}', changeDetection })
export class Chip {
  readonly part = input.required<Part>();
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
      [part]="part"
    />
    {{ other() }}
  `,
  changeDetection,
})
export class App {
  readonly text = signal(
    '# Hi\n\nBuy <stock>A&B</stock> <plain>x</plain>\n\n```js\na < b\n```\n\n- <script>alert(1)</script>\n\n> *q*',
  );
  readonly footnotes = signal(false);
  readonly other = signal(0);
  readonly greeting = inject(Greeting);
  protected readonly stock = Stock;
  protected readonly reference = Reference;
  protected readonly plain = Plain;
  protected readonly codeBlock = CodeView;
  protected readonly part: DrawPart = (part) =>
    part.kind === 'element' && part.name === 'blockquote' ? Box : undefined;
}
