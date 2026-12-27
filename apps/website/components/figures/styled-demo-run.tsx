'use client';
import 'katex/dist/katex.min.css';
import '@deltadown/react/styles.css';
import { createHighlight } from '@deltadown/react/code';
import { html } from '@deltadown/react/html';
import { Formula } from '@deltadown/react/math';
import { Diagram } from '@deltadown/react/mermaid';
import { StyledMarkdown } from '@deltadown/react/ui';
import { useEffect, useState } from 'react';
import dark from 'shiki/themes/github-dark-default.mjs';
import light from 'shiki/themes/github-light-default.mjs';
import { pick } from '@/lib/i18n';

const highlight = createHighlight({
  themes: { light, dark },
  languages: { ts: () => import('shiki/langs/typescript.mjs') },
});
const options = { math: true, footnotes: true, cjkEmphasis: true };
const chinese = {
  cancel: '取消',
  close: '关闭',
  copied: '已复制',
  copy: '复制',
  copyLink: '复制链接',
  diagramFailed: '这张图的写法有错。',
  download: '下载',
  downloadPicture: '下载为图片',
  fullscreen: '全屏',
  linkQuestion: '打开这个网页？',
  open: '打开',
  resetZoom: '原始大小',
  zoomIn: '放大',
  zoomOut: '缩小',
};

export default function StyledDemo({ locale, text }: { locale: string; text: string }) {
  const [end, setEnd] = useState(text.length);
  const streaming = end < text.length;
  useEffect(() => {
    if (!streaming) return;
    const timer = setTimeout(() => { setEnd(end + 6); }, 24);
    return () => { clearTimeout(timer); };
  }, [end, streaming]);
  return (
    <div className="styled-demo not-prose">
      <button type="button" onClick={() => { setEnd(streaming ? text.length : 1); }}>
        {streaming ? pick(locale, { en: 'Show all', zh: '直接看完' }) : pick(locale, { en: 'Play', zh: '播放' })}
      </button>
      <StyledMarkdown
        streaming={streaming}
        animated
        caret
        html={html}
        highlight={highlight}
        options={options}
        components={{ math: Formula }}
        languages={{ mermaid: Diagram }}
        labels={locale === 'zh' ? chinese : undefined}
      >
        {text.slice(0, end)}
      </StyledMarkdown>
    </div>
  );
}
