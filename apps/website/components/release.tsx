import { released } from '@/lib/shared';

interface Props { children: React.ReactNode }

/** Text for the time after the first npm release, and for the time until then. */
export const Released = ({ children }: Props) => (released ? children : null);
export const Unreleased = ({ children }: Props) => (released ? null : children);
