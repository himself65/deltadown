import type { MermaidConfig } from 'mermaid';
import {
  type ComponentType,
  type PointerEvent,
  useContext,
  useEffect,
  useId,
  useRef,
  useState,
} from 'react';
import type { CodeBlockProps } from './index.js';
import { CopyButton, download, Frame, IconButton, KitContext, Overlay, useControl } from './kit.js';

export type { CodeBlockProps } from './index.js';

interface Drawing {
  svg: string;
  url: string;
  width: number;
  height: number;
}

/**
 * Makes a component for `languages={{ mermaid: … }}`. Mermaid itself is loaded with the first
 * diagram, and a diagram is drawn when its block of code is complete.
 */
export function createDiagram(config: MermaidConfig = {}): ComponentType<CodeBlockProps> {
  return function Diagram({ code, done }: CodeBlockProps) {
    const { labels, filename } = useContext(KitContext);
    const [copy, save] = [useControl('diagram', 'copy'), useControl('diagram', 'download')];
    const large = useControl('diagram', 'fullscreen');
    const id = `diagram${useId().replace(/\W/g, '')}`;
    const ref = useRef<HTMLDivElement>(null);
    const [drawing, setDrawing] = useState<Drawing>();
    const [problem, setProblem] = useState<string>();
    const [open, setOpen] = useState(false);

    useEffect(() => {
      if (!done) return;
      let mounted = true;
      setProblem(undefined);
      draw(id, code, { ...(isDark(ref.current) && { theme: 'dark' }), ...config }).then(
        (next) => {
          if (mounted) setDrawing(next);
        },
        (error: unknown) => {
          if (!mounted) return;
          setDrawing(undefined);
          setProblem(error instanceof Error ? error.message : String(error));
        },
      );
      return () => {
        mounted = false;
      };
    }, [id, code, done]);

    const picture = drawing && (
      <img src={drawing.url} width={drawing.width} height={drawing.height} alt={code} />
    );
    const buttons = (
      <>
        {save && drawing && (
          <>
            <IconButton
              icon="picture"
              label={labels.downloadPicture}
              onClick={() => {
                void toPng(drawing).then((blob) => {
                  download(`${filename}.png`, blob);
                });
              }}
            />
            <IconButton
              icon="download"
              label={labels.download}
              onClick={() => {
                download(`${filename}.svg`, drawing.svg, 'image/svg+xml');
              }}
            />
          </>
        )}
        {copy && <CopyButton copy={() => navigator.clipboard.writeText(code)} />}
      </>
    );
    return (
      <div ref={ref}>
        <Frame
          kind="diagram"
          title="mermaid"
          buttons={
            <>
              {buttons}
              {large && drawing && (
                <IconButton
                  icon="fullscreen"
                  label={labels.fullscreen}
                  onClick={() => {
                    setOpen(true);
                  }}
                />
              )}
            </>
          }
        >
          {problem !== undefined && (
            <p data-md="problem" title={problem}>
              {labels.diagramFailed}
            </p>
          )}
          {picture ? (
            <div data-md="canvas">{picture}</div>
          ) : (
            <pre>
              <code>{code}</code>
            </pre>
          )}
        </Frame>
        {open && drawing && (
          <Overlay
            kind="screen"
            label={labels.fullscreen}
            buttons={buttons}
            onClose={() => {
              setOpen(false);
            }}
          >
            <Zoom drawing={drawing} alt={code} />
          </Overlay>
        )}
      </div>
    );
  };
}

/** Draws Mermaid diagrams with the default settings. */
export const Diagram: ComponentType<CodeBlockProps> = createDiagram();

// Mermaid has one configuration for the page, so one diagram is drawn after the other.
let queue: Promise<unknown> = Promise.resolve();

function draw(id: string, code: string, config: MermaidConfig): Promise<Drawing> {
  const next = queue.then(async () => {
    const { default: mermaid } = await import('mermaid');
    mermaid.initialize({
      startOnLoad: false,
      suppressErrorRendering: true,
      ...config,
      // Text as SVG. HTML in an SVG is not shown in every browser, and cannot become a PNG.
      htmlLabels: false,
      // Mermaid 11 and 12 read it here.
      flowchart: { ...config.flowchart, htmlLabels: false },
      securityLevel: 'strict',
    } as MermaidConfig);
    return toDrawing((await mermaid.render(id, code)).svg);
  });
  queue = next.catch(() => {
    // `draw` reports it. The next diagram is drawn anyway.
  });
  return next;
}

/**
 * The diagram is shown as a picture. A picture runs no scripts and loads nothing from other
 * servers, whatever the model has written into it.
 */
function toDrawing(source: string): Drawing {
  const holder = document.createElement('template');
  holder.innerHTML = source;
  const svg = holder.content.querySelector('svg');
  if (!svg) throw new Error('Mermaid returned no picture');
  const [, , width = 0, height = 0] = (svg.getAttribute('viewBox') ?? '')
    .split(/[\s,]+/)
    .map(Number);
  const size = { width: Math.ceil(width) || 640, height: Math.ceil(height) || 360 };
  svg.setAttribute('width', String(size.width));
  svg.setAttribute('height', String(size.height));
  const text = new XMLSerializer().serializeToString(svg);
  return {
    ...size,
    svg: text,
    url: `data:image/svg+xml;charset=utf-8,${encodeURIComponent(text)}`,
  };
}

async function toPng({ url, width, height }: Drawing): Promise<Blob> {
  const image = new Image();
  image.src = url;
  await image.decode();
  const canvas = document.createElement('canvas');
  // Sharp on every screen, and below the limits of the browsers.
  const scale = Math.min(2, 8000 / Math.max(width, height));
  canvas.width = width * scale;
  canvas.height = height * scale;
  canvas.getContext('2d')?.drawImage(image, 0, 0, canvas.width, canvas.height);
  return new Promise((resolve, reject) => {
    canvas.toBlob((blob) => {
      if (blob) resolve(blob);
      else reject(new Error('No picture'));
    }, 'image/png');
  });
}

/** Light text means a dark page. */
function isDark(element: Element | null): boolean {
  if (!element) return false;
  const canvas = document.createElement('canvas').getContext('2d');
  if (!canvas) return false;
  // The canvas turns every notation of a color into numbers.
  canvas.fillStyle = getComputedStyle(element).color;
  canvas.fillRect(0, 0, 1, 1);
  const [red = 0, green = 0, blue = 0] = canvas.getImageData(0, 0, 1, 1).data;
  return red * 0.299 + green * 0.587 + blue * 0.114 > 140;
}

function Zoom({ drawing, alt }: { drawing: Drawing; alt: string }) {
  const { labels } = useContext(KitContext);
  const start = { scale: 1, x: 0, y: 0 };
  const [view, setView] = useState(start);
  const boxRef = useRef<HTMLDivElement>(null);
  const zoom = (factor: number) => {
    setView(({ scale, x, y }) => {
      const next = Math.min(8, Math.max(0.25, scale * factor));
      return { scale: next, x: (x * next) / scale, y: (y * next) / scale };
    });
  };
  useEffect(() => {
    // React listens to the wheel without the right to stop the page from scrolling.
    const element = boxRef.current;
    const wheel = (event: WheelEvent) => {
      event.preventDefault();
      zoom(Math.exp(-event.deltaY / 300));
    };
    element?.addEventListener('wheel', wheel, { passive: false });
    return () => element?.removeEventListener('wheel', wheel);
  });
  const move = (event: PointerEvent) => {
    if (event.buttons !== 1) return;
    const { movementX, movementY } = event;
    setView((view) => ({ ...view, x: view.x + movementX, y: view.y + movementY }));
  };
  return (
    <>
      <div
        ref={boxRef}
        data-md="zoom"
        onPointerDown={(event) => {
          event.currentTarget.setPointerCapture(event.pointerId);
        }}
        onPointerMove={move}
      >
        <img
          src={drawing.url}
          width={drawing.width}
          height={drawing.height}
          alt={alt}
          draggable={false}
          style={{
            transform: `translate(${String(view.x)}px, ${String(view.y)}px) scale(${String(view.scale)})`,
          }}
        />
      </div>
      <div data-md="choices">
        <IconButton
          icon="zoomOut"
          label={labels.zoomOut}
          onClick={() => {
            zoom(1 / 1.25);
          }}
        />
        <IconButton
          icon="reset"
          label={labels.resetZoom}
          onClick={() => {
            setView(start);
          }}
        />
        <IconButton
          icon="zoomIn"
          label={labels.zoomIn}
          onClick={() => {
            zoom(1.25);
          }}
        />
      </div>
    </>
  );
}
