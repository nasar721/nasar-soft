import type { Account, Invoice, JournalHeader, JournalLine } from "../types.ts";

export type ReportPeriod = "all" | "this_month" | "last_month" | "last_3m" | "this_year" | "custom";

function parseLocalDate(value: string): Date | null {
  if (!value) return null;
  const dateOnly = value.slice(0, 10);
  const parts = dateOnly.split("-").map(Number);
  if (parts.length === 3 && parts.every(Number.isFinite)) {
    const date = new Date(parts[0], parts[1] - 1, parts[2]);
    return Number.isNaN(date.getTime()) ? null : date;
  }
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

export function filterHeadersByPeriod(
  headers: JournalHeader[],
  period: ReportPeriod,
  customFrom?: string,
  customTo?: string,
  now = new Date()
): JournalHeader[] {
  if (period === "all") return headers;
  let start: Date;
  let end: Date;
  if (period === "this_month") {
    start = new Date(now.getFullYear(), now.getMonth(), 1);
    end = new Date(now.getFullYear(), now.getMonth() + 1, 1);
  } else if (period === "last_month") {
    start = new Date(now.getFullYear(), now.getMonth() - 1, 1);
    end = new Date(now.getFullYear(), now.getMonth(), 1);
  } else if (period === "last_3m") {
    start = new Date(now.getFullYear(), now.getMonth() - 2, 1);
    end = new Date(now.getFullYear(), now.getMonth() + 1, 1);
  } else if (period === "this_year") {
    start = new Date(now.getFullYear(), 0, 1);
    end = new Date(now.getFullYear() + 1, 0, 1);
  } else {
    start = customFrom ? parseLocalDate(customFrom) || new Date(0) : new Date(0);
    const customEnd = customTo ? parseLocalDate(customTo) : null;
    end = customEnd ? new Date(customEnd.getFullYear(), customEnd.getMonth(), customEnd.getDate() + 1) : new Date(8640000000000000);
  }
  return headers.filter((header) => {
    const date = parseLocalDate(header.date);
    return !!date && date >= start && date < end;
  });
}

export interface MonthlyJournalTrend {
  key: string;
  label: string;
  income: number;
  expense: number;
  profit: number;
}

const MONTHS = [
  "يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو",
  "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر",
];

export function computeMonthlyJournalTrends(
  headers: JournalHeader[],
  lines: JournalLine[],
  accounts: Account[],
  monthsCount = 6,
  now = new Date()
): MonthlyJournalTrend[] {
  const safeCount = Math.max(1, Math.min(24, Math.floor(monthsCount) || 6));
  const points: MonthlyJournalTrend[] = [];
  const indexByKey = new Map<string, number>();
  for (let offset = safeCount - 1; offset >= 0; offset -= 1) {
    const date = new Date(now.getFullYear(), now.getMonth() - offset, 1);
    const key = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}`;
    indexByKey.set(key, points.length);
    points.push({ key, label: MONTHS[date.getMonth()], income: 0, expense: 0, profit: 0 });
  }

  const headerById = new Map(headers.map((header) => [header.id, header]));
  const accountById = new Map(accounts.map((account) => [account.id, account]));
  for (const line of lines) {
    const header = headerById.get(line.headerId);
    if (!header || header.txType === "INITIAL" || header.txType === "TRANSFER") continue;
    const date = parseLocalDate(header.date);
    if (!date) continue;
    const key = `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}`;
    const index = indexByKey.get(key);
    if (index === undefined) continue;
    const account = accountById.get(line.accountId);
    if (!account) continue;
    if (account.type === "INCOME") points[index].income += line.credit - line.debit;
    if (account.type === "EXPENSE") points[index].expense += line.debit - line.credit;
  }

  return points.map((point) => ({
    ...point,
    income: Number(point.income.toFixed(2)),
    expense: Number(point.expense.toFixed(2)),
    profit: Number((point.income - point.expense).toFixed(2)),
  }));
}

export interface InvoiceAgingBucket {
  key: "d0_30" | "d31_60" | "d61_90" | "d90_plus";
  label: string;
  receivable: number;
  payable: number;
  receivableCount: number;
  payableCount: number;
}

export function computeInvoiceAging(
  invoices: Invoice[],
  now = new Date()
): { buckets: InvoiceAgingBucket[]; totalReceivable: number; totalPayable: number } {
  const buckets: InvoiceAgingBucket[] = [
    { key: "d0_30", label: "0–30 يوم", receivable: 0, payable: 0, receivableCount: 0, payableCount: 0 },
    { key: "d31_60", label: "31–60 يوم", receivable: 0, payable: 0, receivableCount: 0, payableCount: 0 },
    { key: "d61_90", label: "61–90 يوم", receivable: 0, payable: 0, receivableCount: 0, payableCount: 0 },
    { key: "d90_plus", label: "أكثر من 90 يوم", receivable: 0, payable: 0, receivableCount: 0, payableCount: 0 },
  ];
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  let totalReceivable = 0;
  let totalPayable = 0;

  for (const invoice of invoices) {
    const remaining = Number(invoice.balanceAmount);
    if (!Number.isFinite(remaining) || remaining <= 0.01) continue;
    const date = parseLocalDate(invoice.date);
    if (!date) continue;
    const ageDays = Math.max(0, Math.floor((today - date.getTime()) / 86400000));
    const index = ageDays <= 30 ? 0 : ageDays <= 60 ? 1 : ageDays <= 90 ? 2 : 3;
    if (invoice.type === "SALE") {
      buckets[index].receivable += remaining;
      buckets[index].receivableCount += 1;
      totalReceivable += remaining;
    } else {
      buckets[index].payable += remaining;
      buckets[index].payableCount += 1;
      totalPayable += remaining;
    }
  }

  return {
    buckets: buckets.map((bucket) => ({
      ...bucket,
      receivable: Number(bucket.receivable.toFixed(2)),
      payable: Number(bucket.payable.toFixed(2)),
    })),
    totalReceivable: Number(totalReceivable.toFixed(2)),
    totalPayable: Number(totalPayable.toFixed(2)),
  };
}
