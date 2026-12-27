<script setup lang="ts">
import { Markdown } from '@deltadown/vue';
import '@deltadown/vue/styles.css';

defineProps<{ text: string; streaming: boolean }>();
</script>

<template>
  <div class="deltadown">
    <Markdown :text="text" :streaming="streaming" />
  </div>
</template>
