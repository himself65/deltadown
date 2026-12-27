import { createIncremarkParser } from '@incremark/core';
import { MicromarkAstBuilder } from '@incremark/core/engines/micromark';
import markdown from 'markdown-wasm';
import { parser, parser_end, parser_write } from 'streaming-markdown';

// Initialize the shared Wasm module before constructing any streams.
await markdown.ready;

function astStream(options) {
  const stream = createIncremarkParser(options);
  let ast = stream.getAst();
  return {
    write(delta) {
      ast = stream.append(delta).ast;
      return ast.children.length;
    },
    end() {
      ast = stream.finalize().ast;
      return ast.children.length;
    },
    output: () => ast,
  };
}

// These callbacks exercise the parser without constructing a DOM or token tree.
const renderer = {
  add_token(counts) {
    counts.starts++;
  },
  end_token(counts) {
    counts.ends++;
  },
  add_text(counts, text) {
    counts.texts++;
    counts.textUnits += text.length;
  },
  set_attr(counts, _type, value) {
    counts.attributes++;
    counts.attributeUnits += value.length;
  },
};

function streaming() {
  const counts = { starts: 0, ends: 0, texts: 0, textUnits: 0, attributes: 0, attributeUnits: 0 };
  const stream = parser({ ...renderer, data: counts });
  const events = () => counts.starts + counts.ends + counts.texts + counts.attributes;
  return {
    write(delta) {
      parser_write(stream, delta);
      return events();
    },
    end() {
      parser_end(stream);
      return events();
    },
    output: () => ({ ...counts }),
  };
}

const flags = markdown.ParseFlags;
const gfm = {
  parseFlags:
    flags.TABLES |
    flags.STRIKETHROUGH |
    flags.TASK_LISTS |
    flags.PERMISSIVE_URL_AUTO_LINKS |
    flags.PERMISSIVE_EMAIL_AUTO_LINKS |
    flags.PERMISSIVE_WWW_AUTOLINKS,
};

// This API only accepts complete documents. Source assembly, UTF-8 conversion
// and decoding the result into a JS string all occur in write().
function md4c() {
  let source = '';
  let html = '';
  return {
    write(delta) {
      source += delta;
      html = markdown.parse(source, gfm);
      return html.length;
    },
    end: () => html.length,
    output: () => html,
  };
}

export const engines = {
  incremark: () => astStream({ gfm: true, astBuilder: MicromarkAstBuilder }),
  incremarkDefault: () => astStream({ gfm: true }),
  streaming,
  md4c,
};
