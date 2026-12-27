import { rehypeCodeDefaultOptions } from 'fumadocs-core/mdx-plugins';
import { defineConfig } from 'fumadocs-mdx/config';
import { transformerTwoslash } from 'fumadocs-twoslash';
import { dark, light } from './lib/code-theme';

export default defineConfig({
  mdxOptions: {
    rehypeCodeOptions: {
      themes: { light, dark },
      transformers: [
        ...(rehypeCodeDefaultOptions.transformers ?? []),
        // An error in a sample stops the build.
        // The style sheet of KaTeX has no types. In an application they come from its bundler.
        transformerTwoslash({
          twoslashOptions: { compilerOptions: { types: ['node'], noUncheckedSideEffectImports: false } },
        }),
      ],
    },
  },
});
