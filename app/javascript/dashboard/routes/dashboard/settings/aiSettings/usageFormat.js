// Formatação e datas compartilhadas pelas abas Uso e Relatório de uso.

const pad = n => String(n).padStart(2, '0');

// Data local em YYYY-MM-DD (toISOString usaria UTC e pode virar o dia).
export const isoDate = date =>
  `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;

export const today = () => isoDate(new Date());

export const daysAgo = days => {
  const date = new Date();
  date.setDate(date.getDate() - days);
  return isoDate(date);
};

export const defaultPeriod = () => ({ since: daysAgo(29), until: today() });

export const formatNumber = (value, locale) =>
  new Intl.NumberFormat(locale).format(Number(value || 0));

export const formatPercent = (value, locale) =>
  `${new Intl.NumberFormat(locale, { maximumFractionDigits: 1 }).format(
    Number(value || 0)
  )}%`;

// Custos de IA são frações de centavo: até 4 casas.
export const formatUsd = (value, locale) =>
  new Intl.NumberFormat(locale, {
    style: 'currency',
    currency: 'USD',
    minimumFractionDigits: 2,
    maximumFractionDigits: 4,
  }).format(Number(value || 0));

// Timestamp (segundos) ao meio-dia local do dia, como o BarChart espera.
export const dayTimestamp = day =>
  Math.floor(new Date(`${day}T12:00:00`).getTime() / 1000);
