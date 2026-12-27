import {
  type ComponentProps,
  type ComponentType,
  createContext,
  type ReactNode,
  useContext,
  useEffect,
  useRef,
  useState,
} from 'react';

export interface Labels {
  cancel: string;
  close: string;
  copied: string;
  copy: string;
  copyLink: string;
  diagramFailed: string;
  download: string;
  downloadPicture: string;
  fullscreen: string;
  linkQuestion: string;
  open: string;
  resetZoom: string;
  zoomIn: string;
  zoomOut: string;
}

export const labels: Labels = {
  cancel: 'Cancel',
  close: 'Close',
  copied: 'Copied',
  copy: 'Copy',
  copyLink: 'Copy link',
  diagramFailed: 'This diagram has an error.',
  download: 'Download',
  downloadPicture: 'Download as picture',
  fullscreen: 'Full screen',
  linkQuestion: 'Open this page?',
  open: 'Open',
  resetZoom: 'Original size',
  zoomIn: 'Larger',
  zoomOut: 'Smaller',
};

const paths = {
  check: 'M3 8.5l3.2 3.2L13 4.8',
  close: 'M4 4l8 8M12 4l-8 8',
  copy: 'M5.5 5.5v-3h8v8h-3M2.5 5.5h8v8h-8z',
  download: 'M8 2.5v8M4.8 7.6L8 10.8l3.2-3.2M2.5 13.5h11',
  fullscreen: 'M2.5 6v-3.5H6M10 2.5h3.5V6M13.5 10v3.5H10M6 13.5H2.5V10',
  picture: 'M2.5 3h11v10h-11zM3 11l3.2-3.2 2.4 2.4 1.8-1.8L13 11',
  reset: 'M3 8a5 5 0 1 0 1.6-3.7M3 2.5v3h3',
  zoomIn: 'M8 3.5v9M3.5 8h9',
  zoomOut: 'M3.5 8h9',
};
export type IconName = keyof typeof paths;
export type Icons = Partial<Record<IconName, ComponentType>>;

export interface Controls {
  /** Buttons on tables: copy, download as CSV, full screen. */
  table?: boolean | { copy?: boolean; download?: boolean; fullscreen?: boolean };
  /** Buttons on blocks of code: copy, download. */
  code?: boolean | { copy?: boolean; download?: boolean };
  /** Buttons on diagrams: copy the source, download as SVG and PNG, full screen with zoom. */
  diagram?: boolean | { copy?: boolean; download?: boolean; fullscreen?: boolean };
  /** A button on pictures: download. */
  image?: boolean;
}

export interface Kit {
  labels: Labels;
  icons: Icons;
  controls: boolean | Controls;
  /** Name of a downloaded file, without its ending. */
  filename: string;
  codeMaxHeight: number | string | undefined;
  tableMaxHeight: number | string | undefined;
  lineNumbers: boolean;
}

export const KitContext = createContext<Kit>({
  labels,
  icons: {},
  controls: true,
  filename: 'download',
  codeMaxHeight: undefined,
  tableMaxHeight: undefined,
  lineNumbers: false,
});

export function useControl(kind: keyof Controls, name: 'copy' | 'download' | 'fullscreen') {
  const { controls } = useContext(KitContext);
  if (typeof controls === 'boolean') return controls;
  const own = controls[kind] ?? true;
  return typeof own === 'boolean' ? own : ((own as Record<string, boolean>)[name] ?? true);
}

export function Icon({ name }: { name: IconName }) {
  const Own = useContext(KitContext).icons[name];
  if (Own) return <Own />;
  return (
    <svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" data-md="icon">
      <path d={paths[name]} fill="none" stroke="currentColor" strokeWidth="1.25" />
    </svg>
  );
}

export function IconButton({
  icon,
  label,
  ...props
}: { icon: IconName; label: string } & ComponentProps<'button'>) {
  return (
    <button type="button" aria-label={label} title={label} data-md="button" {...props}>
      <Icon name={icon} />
    </button>
  );
}

/** Says for two seconds that it has copied. */
export function CopyButton({ copy, label }: { copy: () => Promise<void>; label?: string }) {
  const { labels } = useContext(KitContext);
  const [copied, setCopied] = useState(false);
  useEffect(() => {
    if (!copied) return;
    const timer = setTimeout(() => {
      setCopied(false);
    }, 2000);
    return () => {
      clearTimeout(timer);
    };
  }, [copied]);
  const text = copied ? labels.copied : (label ?? labels.copy);
  const onClick = () => {
    // The browser can refuse, for example on a page without HTTPS.
    copy().then(
      () => {
        setCopied(true);
      },
      () => {
        // The button stays as it is.
      },
    );
  };
  return <IconButton icon={copied ? 'check' : 'copy'} label={text} onClick={onClick} />;
}

export function download(name: string, content: string | Blob, type = 'text/plain'): void {
  const blob = typeof content === 'string' ? new Blob([content], { type }) : content;
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = name;
  link.click();
  setTimeout(() => {
    URL.revokeObjectURL(url);
  }, 1000);
}

/** The line above a table, a block of code or a diagram. */
export function Frame({
  kind,
  title,
  buttons,
  children,
}: {
  kind: string;
  title?: ReactNode;
  buttons: ReactNode;
  children: ReactNode;
}) {
  return (
    <div data-md={kind}>
      <div data-md="bar">
        <span data-md="title">{title}</span>
        {buttons}
      </div>
      {children}
    </div>
  );
}

/** A dialog on top of the page. It closes with Escape, with its button, and with a click beside it. */
export function Overlay({
  kind,
  label,
  buttons,
  onClose,
  children,
}: {
  kind: string;
  label: string;
  buttons?: ReactNode;
  onClose: () => void;
  children: ReactNode;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  const { labels } = useContext(KitContext);
  useEffect(() => {
    const dialog = ref.current;
    if (dialog && !dialog.open) dialog.showModal();
    return () => dialog?.close();
  }, []);
  return (
    // biome-ignore lint/a11y/useKeyWithClickEvents: Escape closes a dialog.
    <dialog
      ref={ref}
      data-md={kind}
      aria-label={label}
      onClose={onClose}
      onClick={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <div data-md="bar">
        <span data-md="title">{label}</span>
        {buttons}
        <IconButton icon="close" label={labels.close} onClick={onClose} />
      </div>
      {children}
    </dialog>
  );
}
