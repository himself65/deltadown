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
        transformerTwoslash({ twoslashOptions: { compilerOptions: { types: ['node'] } } }),
      ],
    },
  },
});
