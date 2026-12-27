import { packageName } from '@/lib/shared';

/** A delta that points down. Its right side is a slash of its own: the text that has just arrived. */
export function Mark({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 64 64" aria-hidden className={className}>
      <path fill="currentColor" d="M2 6H41.22L21.61 39.96Z" />
      <path className="fill-slash" d="M47.57 6H62L32 57.96L24.78 45.46Z" />
    </svg>
  );
}

export function Logo() {
  return (
    <>
      <Mark className="size-[1.1875rem]" />
      <span className="text-[0.9375rem] font-semibold tracking-tight">{packageName}</span>
    </>
  );
}
