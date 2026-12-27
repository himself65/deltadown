<script setup lang="ts">
import { createIncrementalLexer } from 'deltadown';
import DOMPurify from 'dompurify';
import { Marked, type Token } from 'marked';
import { shallowRef } from 'vue';

const stream = createIncrementalLexer();
const marked = new Marked();
const tokens = shallowRef<Token[]>([]);
const html = (token: Token) => DOMPurify.sanitize(marked.parser([token]));

defineExpose({
  write(chunk: string) {
    tokens.value = stream.write(chunk);
  },
});
</script>

<template>
  <div v-for="(token, i) in tokens" :key="i" v-memo="[token]" v-html="html(token)" />
</template>
