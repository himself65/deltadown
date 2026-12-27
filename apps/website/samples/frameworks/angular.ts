import { Component, Pipe, signal } from '@angular/core';
import { createIncrementalLexer } from 'deltadown';
import { Marked, type Token } from 'marked';

const marked = new Marked();

@Pipe({ name: 'markdown' })
export class MarkdownPipe {
  transform(token: Token) {
    return marked.parser([token]);
  }
}

// Angular sanitizes what it puts into innerHTML.
@Component({
  selector: 'app-answer',
  imports: [MarkdownPipe],
  template: `@for (token of tokens(); track $index) {
    <div [innerHTML]="token | markdown"></div>
  }`,
})
export class Answer {
  private stream = createIncrementalLexer();
  tokens = signal<Token[]>([]);

  write(chunk: string) {
    this.tokens.set(this.stream.write(chunk));
  }
}
