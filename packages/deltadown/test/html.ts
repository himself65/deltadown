/** The same page as a string, whatever the serializer: attributes in order, no blank lines. */
export function normal(html: string): string {
  const template = document.createElement('template');
  template.innerHTML = html;
  return lines(template.content).join('\n');
}

function lines(node: Node, inPre = false): string[] {
  const out: string[] = [];
  let text = '';
  const flush = () => {
    const shown = inPre ? text : text.replace(/\s+/g, ' ');
    if (shown.trim()) out.push(JSON.stringify(inPre ? shown : shown.trim()));
    text = '';
  };
  for (const child of node.childNodes) {
    if (child.nodeType === 3) text += String(child.textContent);
    // React asks for pictures early with <link rel="preload">.
    if (!(child instanceof HTMLElement) || child.tagName === 'LINK') continue;
    flush();
    const name = child.tagName.toLowerCase();
    const attributes = [...child.attributes].map(({ name, value }) => attribute(name, value));
    out.push(`<${[name, ...attributes.filter(Boolean).sort()].join(' ')}>`);
    out.push(...lines(child, inPre || name === 'pre').map((line) => `  ${line}`));
  }
  flush();
  return out;
}

function attribute(name: string, value: string): string {
  if (name === 'class' && value.includes('task-list')) return '';
  if (name === 'align') return `align=${value}`;
  if (name === 'style') return `align=${String(/text-align:\s*(\w+)/.exec(value)?.[1])}`;
  // The browser encodes the address of a link. Marked does it in the HTML.
  if (name === 'href' || name === 'src') return `${name}=${encodeURI(value).replace(/%25/g, '%')}`;
  return `${name}=${value}`;
}
