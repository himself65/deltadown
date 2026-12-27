import {
  ApplicationRef,
  ChangeDetectionStrategy,
  Component,
  type ComponentRef,
  computed,
  createComponent,
  DestroyRef,
  ElementRef,
  EnvironmentInjector,
  effect,
  Injector,
  inject,
  input,
  reflectComponentType,
  type Type,
  untracked,
  ViewEncapsulation,
} from '@angular/core';
import {
  createMarkdown,
  type Component as Draw,
  type MarkdownSettings,
  type Markdown as Renderer,
} from '@deltadown/dom';

export { type CodeBlockProps, html, type MathProps, type TagProps } from '@deltadown/dom';

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. Inputs: `CodeBlockProps`. */
  codeBlock?: Type<unknown> | undefined;
  /** A formula. Needs `options.math`. Inputs: `MathProps`. */
  math?: Type<unknown> | undefined;
  /** The name of another element in place of a plain one. Only the two above can be components. */
  [name: string]: string | Type<unknown> | undefined;
}

interface Settings extends Pick<MarkdownSettings, 'options' | 'html' | 'id'> {
  tags: Record<string, Type<unknown>> | undefined;
  components: Components | undefined;
}

/** A component of the application that is on the page. */
interface Mounted {
  ref: ComponentRef<unknown>;
  /** The inputs that it declares. */
  inputs: ReadonlySet<string>;
  /** The values that it has. */
  values: Map<string, unknown>;
}

/** Draws Markdown that is still arriving. What did not change is not touched. */
@Component({
  selector: 'deltadown-markdown',
  template: '',
  styles: 'deltadown-markdown { display: block }',
  encapsulation: ViewEncapsulation.None,
  changeDetection: ChangeDetectionStrategy.OnPush,
  // Angular does not know the elements in here, so it cannot take them over from the server.
  host: { ngSkipHydration: 'true' },
})
export class Markdown {
  /** The complete text so far. */
  readonly text = input.required<string>();
  /** Pass `false` with the last text: marks that were still open are shown as they are. */
  readonly streaming = input(true);
  /** The grammar, as for `createIncrementalLexer`. A name in `tags` needs no rule of its own. */
  readonly options = input<MarkdownSettings['options']>();
  /** Components for your own tags, by name. Inputs: `TagProps`. */
  readonly tags = input<Record<string, Type<unknown>>>();
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  readonly components = input<Components>();
  /** Draws HTML: pass `html`. Without it, HTML is text. */
  readonly html = input<MarkdownSettings['html']>();
  /** The start of the ids of footnotes. Set it if one page has more than one text with footnotes. */
  readonly id = input<string>();

  readonly #root = inject<ElementRef<Element>>(ElementRef).nativeElement;
  readonly #application = inject(ApplicationRef);
  readonly #injectors = {
    environmentInjector: inject(EnvironmentInjector),
    elementInjector: inject(Injector),
  };
  readonly #mounted = new Map<Element, Mounted>();

  /** Templates make new objects in place, so they are compared by what is in them. */
  readonly #settings = computed<Settings>(
    () => ({
      options: this.options(),
      tags: this.tags(),
      components: this.components(),
      html: this.html(),
      id: this.id(),
    }),
    { equal: isSame },
  );

  constructor() {
    let last: Settings | undefined;
    let renderer: Renderer | undefined;
    effect(() => {
      const settings = this.#settings();
      const text = this.text();
      const streaming = this.streaming();
      untracked(() => {
        if (!renderer || settings !== last) {
          last = settings;
          renderer = this.#create(settings);
        }
        renderer.update(text, streaming);
        this.#destroy((element) => !this.#root.contains(element));
      });
    });
    inject(DestroyRef).onDestroy(() => {
      this.#destroy(() => true);
    });
  }

  #create(settings: Settings): Renderer {
    const tags: Record<string, Draw<object>> = {};
    for (const [name, type] of Object.entries(settings.tags ?? {}))
      tags[name] = (props, last) => this.#draw(type, props, last);
    const components: Record<string, string | Draw<object>> = {};
    for (const [name, other] of Object.entries(settings.components ?? {})) {
      if (typeof other === 'string') components[name] = other;
      else if (other && (name === 'codeBlock' || name === 'math'))
        components[name] = (props, last) => this.#draw(other, props, last);
    }
    return createMarkdown(this.#root, { ...settings, tags, components });
  }

  #draw(type: Type<unknown>, props: object, last?: Element): Element {
    let mounted = last && this.#mounted.get(last);
    if (!mounted) {
      const ref = createComponent(type, this.#injectors);
      const inputs = reflectComponentType(type)?.inputs.map((input) => input.templateName);
      mounted = { ref, inputs: new Set(inputs), values: new Map() };
      this.#mounted.set(ref.location.nativeElement as Element, mounted);
      this.#application.attachView(ref.hostView);
    }
    const { ref, inputs, values } = mounted;
    for (const [name, value] of Object.entries(props)) {
      if (!inputs.has(name) || (values.has(name) && isSame(values.get(name), value))) continue;
      values.set(name, value);
      ref.setInput(name, value);
    }
    return ref.location.nativeElement as Element;
  }

  #destroy(gone: (element: Element) => boolean): void {
    for (const [element, { ref }] of this.#mounted) {
      if (!gone(element)) continue;
      this.#mounted.delete(element);
      ref.destroy();
    }
  }
}

/** Plain objects and lists are the same if what is in them is. */
function isSame(a: unknown, b: unknown): boolean {
  if (Object.is(a, b)) return true;
  if (typeof a !== 'object' || typeof b !== 'object' || !a || !b) return false;
  const before = new Map<string, unknown>(Object.entries(a));
  const now = Object.entries(b);
  return (
    Array.isArray(a) === Array.isArray(b) &&
    before.size === now.length &&
    now.every(([key, value]) => before.has(key) && isSame(before.get(key), value))
  );
}
