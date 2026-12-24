import { Smartphone } from 'lucide-react';

interface NativeAppCalloutProps {
  text: string;
}

export function NativeAppCallout({ text }: NativeAppCalloutProps) {
  return (
    <div className="flex items-start gap-2.5 rounded-2xl bg-[var(--wcig-card)] p-3 text-xs leading-relaxed text-[var(--wcig-text-secondary)]">
      <Smartphone className="mt-0.5 h-4 w-4 shrink-0 text-[var(--wcig-ios-blue)]" />
      <span>{text}</span>
    </div>
  );
}
