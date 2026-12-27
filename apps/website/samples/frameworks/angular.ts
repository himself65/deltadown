import { Component, input } from '@angular/core';
import { Markdown } from '@deltadown/angular';

// Add @deltadown/angular/styles.css to "styles" in angular.json.
@Component({
  selector: 'app-answer',
  imports: [Markdown],
  template: `
    <deltadown-markdown class="deltadown" [text]="text()" [streaming]="streaming()" />
  `,
})
export class Answer {
  text = input.required<string>();
  streaming = input(false);
}
