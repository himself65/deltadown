import { registerHooks } from 'node:module';

// The bundle for Node.js has only the public functions. A test that imports this file first can
// also import the files of `src/`, which name each other as in the bundle.
registerHooks({
  resolve(name, context, next) {
    const local = name.startsWith('./') && context.parentURL?.includes('/src/');
    return next(local ? name.replace(/\.js$/, '.ts') : name, context);
  },
});
