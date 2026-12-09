import { createI18n } from "../../../modules/i18n/i18n";

export function localize(catalog: string): (key: string) => string {
  const lookup = createI18n([catalog]);
  return (key: string): string => lookup(0, key);
}
