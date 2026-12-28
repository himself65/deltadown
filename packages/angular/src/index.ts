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
  InjectionToken,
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
  type DrawParts,
  type MarkdownSettings,
  type Part,
  type Markdown as Renderer,
} from '@deltadown/dom';

export {
  type CodeBlockProps,
  html,
  type MathProps,
  type Part,
  type TagProps,
} from '@deltadown/dom';

export interface Components {
  /** A whole block of code, in place of `pre` and `code`. Inputs: `CodeBlockProps`. */
  codeBlock?: Type<unknown> | undefined;
  /** A formula. Needs `options.math`. Inputs: `MathProps`. */
  math?: Type<unknown> | undefined;
  /** The name of another element in place of a plain one. Only the two above can be components. */
  [name: string]: string | Type<unknown> | undefined;
}

/**
 * Finds the component for any part, at any depth. For `undefined` the part is drawn as usual, and
 * for `null` not at all. The component gets the input `part`, and draws what is in it with
 * `<deltadown-parts>`.
 */
export type DrawPart = (part: Part) => Type<unknown> | null | undefined;

interface Settings extends Pick<MarkdownSettings, 'options' | 'pendingTags' | 'html' | 'id'> {
  tags: Record<string, Type<unknown>> | undefined;
  components: Components | undefined;
  part: DrawPart | undefined;
}

/** A component of the application that is on the page. */
interface Mounted {
  ref: ComponentRef<unknown>;
  type: Type<unknown>;
  /** The inputs that it declares. */
  inputs: ReadonlySet<string>;
  /** The values that it has. */
  values: Map<string, unknown>;
}

/** The text around it. `add` is for an element that is drawn into, and returns what removes it. */
interface Around {
  draw: DrawParts;
  add: (root: Element) => () => void;
}

const AROUND = new InjectionToken<Around>('deltadown-parts');

/** Draws parts as usual, inside of a component from `part`: `[parts]="part().children"`. */
@Component({
  selector: 'deltadown-parts',
  template: '',
  styles: 'deltadown-parts { display: contents }',
  encapsulation: ViewEncapsulation.None,
  changeDetection: ChangeDetectionStrategy.OnPush,
  host: { ngSkipHydration: 'true' },
})
export class Parts {
  readonly parts = input.required<readonly Part[]>();

  constructor() {
    const root = inject<ElementRef<Element>>(ElementRef).nativeElement;
    const { draw, add } = inject(AROUND);
    inject(DestroyRef).onDestroy(add(root));
    effect(() => {
      const parts = this.parts();
      untracked(() => {
        draw(root, parts);
      });
    });
  }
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
  /**
   * Draws the component of a tag from the end of its name on, with `pending` and the attributes
   * that are complete. Without it, nothing is drawn until the opening tag is complete.
   */
  readonly pendingTags = input(false);
  /** Your elements in place of the plain ones. Pictures are text until there is an `img`. */
  readonly components = input<Components>();
  /** Draws any part your way. It comes before `tags` and `components`. */
  readonly part = input<DrawPart>();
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
  /** Where components can be. Those of `Parts` may be in a shadow root, or off the page for now. */
  readonly #roots = new Set([this.#root]);
  /** Whether something is drawn or destroyed. */
  #busy = false;

  /** Templates make new objects in place, so they are compared by what is in them. */
  readonly #settings = computed<Settings>(
    () => ({
      options: this.options(),
      tags: this.tags(),
      pendingTags: this.pendingTags(),
      components: this.components(),
      part: this.part(),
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
        const { update } = renderer;
        this.#run(() => {
          update(text, streaming);
        });
      });
    });
    inject(DestroyRef).onDestroy(() => {
      this.#roots.clear();
      this.#run(() => undefined);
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
    const { part } = settings;
    return createMarkdown(this.#root, {
      ...settings,
      tags,
      components,
      part:
        part &&
        ((view, draw, last) => {
          const type = part(view);
          return type && this.#draw(type, { part: view }, last, draw);
        }),
    });
  }

  #draw(type: Type<unknown>, props: object, last?: Element, draw?: DrawParts): Element {
    let mounted = last && this.#mounted.get(last);
    if (mounted?.type !== type) {
      const ref = createComponent(type, draw ? this.#inside(draw) : this.#injectors);
      const inputs = reflectComponentType(type)?.inputs.map((input) => input.templateName);
      mounted = { ref, type, inputs: new Set(inputs), values: new Map() };
      this.#mounted.set(ref.location.nativeElement as Element, mounted);
      this.#application.attachView(ref.hostView);
    }
    const { ref, inputs, values } = mounted;
    for (const [name, value] of Object.entries(props)) {
      if (!inputs.has(name) || (values.has(name) && isSame(values.get(name), value))) continue;
      values.set(name, value);
      ref.setInput(name, value);
    }
    // Now, and not one level with each pass: Angular stops after ten.
    if (draw) ref.changeDetectorRef.detectChanges();
    return ref.location.nativeElement as Element;
  }

  /** For components that draw what is in their part. */
  #inside(draw: DrawParts) {
    const { environmentInjector, elementInjector: parent } = this.#injectors;
    const useValue: Around = {
      draw: (into, parts) => {
        this.#run(() => {
          draw(into, parts);
        });
      },
      add: (root) => {
        this.#roots.add(root);
        return () => {
          this.#run(() => {
            this.#roots.delete(root);
          });
        };
      },
    };
    const providers = [{ provide: AROUND, useValue }];
    return { environmentInjector, elementInjector: Injector.create({ parent, providers }) };
  }

  /** Draws, and destroys the components that are in none of the roots after that. */
  #run(work: () => void): void {
    if (this.#busy) {
      work();
      return;
    }
    this.#busy = true;
    try {
      work();
      // A component that is destroyed can have others in it.
      let before: number;
      do {
        before = this.#roots.size;
        for (const [element, { ref }] of this.#mounted) {
          if (this.#isThere(element)) continue;
          this.#mounted.delete(element);
          ref.destroy();
        }
      } while (this.#roots.size < before);
    } finally {
      this.#busy = false;
    }
  }

  #isThere(element: Element): boolean {
    for (const root of this.#roots) if (root.contains(element)) return true;
    return false;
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
