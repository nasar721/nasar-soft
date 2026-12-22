import type { Account, JournalHeader, JournalLine, TransactionType } from "../types.ts";

export interface LearnedCategorySuggestion {
  category: string;
  confidence: number;
  examples: number;
  matchedTerms: string[];
}

const STOP_WORDS = new Set(["من","الى","إلى","في","على","عن","مع","هذا","هذه","تم","دفع","شراء","بيع","فاتورة","مبلغ","نقدا","نقدًا","الى","جنيه","ريال","دولار"]);

export function normalizeLearningText(value: string): string {
  return value.toLowerCase()
    .replace(/[أإآ]/g, "ا")
    .replace(/ة/g, "ه")
    .replace(/ى/g, "ي")
    .replace(/[^\u0600-\u06FFa-z0-9\s]/gi, " ")
    .replace(/\s+/g, " ")
    .trim();
}

function terms(value: string): string[] {
  return Array.from(new Set(normalizeLearningText(value).split(" ")
    .filter(word => word.length >= 3 && !STOP_WORDS.has(word))));
}

function categoryFromAccount(account: Account, type: TransactionType): string | null {
  if (type === "INCOME") {
    if (account.id === "acc_sales" || /مبيع/.test(account.name)) return "مبيعات";
    if (/خدم/.test(account.name)) return "خدمات";
    return "أخرى";
  }
  if (account.id === "acc_purchases" || /مشتري/.test(account.name)) return "مشتريات";
  if (/ايجار/.test(normalizeLearningText(account.name))) return "إيجار";
  if (/رواتب|اجور/.test(normalizeLearningText(account.name))) return "رواتب";
  if (/تسويق|اعلان/.test(normalizeLearningText(account.name))) return "تسويق";
  if (/صيانه/.test(normalizeLearningText(account.name))) return "صيانة";
  return "أخرى";
}

/**
 * Learns only from posted journal entries. A suggestion is returned only when
 * a description shares a meaningful term with at least two historical entries.
 * The user remains in control and must select the suggestion.
 */
export function suggestCategoryFromHistory(
  description: string,
  type: TransactionType,
  headers: JournalHeader[],
  lines: JournalLine[],
  accounts: Account[]
): LearnedCategorySuggestion | null {
  if (type === "TRANSFER") return null;
  const queryTerms = terms(description);
  if (queryTerms.length === 0) return null;

  const accountById = new Map(accounts.map(account => [account.id, account]));
  const linesByHeader = new Map<string, JournalLine[]>();
  for (const line of lines) {
    const group = linesByHeader.get(line.headerId) ?? [];
    group.push(line);
    linesByHeader.set(line.headerId, group);
  }

  const votes = new Map<string, { score: number; examples: number; matched: Set<string> }>();
  for (const header of headers) {
    if (header.txType === "INITIAL" || header.txType === "TRANSFER") continue;
    const entryLines = linesByHeader.get(header.id) ?? [];
    const expectedType = type === "INCOME" ? "INCOME" : "EXPENSE";
    const categoryLine = entryLines.find(line => {
      const account = accountById.get(line.accountId);
      return account?.type === expectedType && (line.credit > 0 || line.debit > 0);
    });
    if (!categoryLine) continue;
    const account = accountById.get(categoryLine.accountId);
    if (!account) continue;
    const category = categoryFromAccount(account, type);
    if (!category) continue;
    const historyTerms = terms(header.description);
    const overlap = queryTerms.filter(term => historyTerms.some(old => old === term || old.includes(term) || term.includes(old)));
    if (overlap.length === 0) continue;
    const item = votes.get(category) ?? { score: 0, examples: 0, matched: new Set<string>() };
    item.score += overlap.reduce((sum, term) => sum + Math.min(8, term.length), 0);
    item.examples += 1;
    overlap.forEach(term => item.matched.add(term));
    votes.set(category, item);
  }

  const ranked = Array.from(votes.entries()).sort((a,b) => b[1].score - a[1].score);
  const best = ranked[0];
  if (!best || best[1].examples < 2) return null;
  const secondScore = ranked[1]?.[1].score ?? 0;
  const confidence = best[1].score / Math.max(1, best[1].score + secondScore);
  if (confidence < 0.6) return null;
  return {
    category: best[0],
    confidence: Math.round(confidence * 100),
    examples: best[1].examples,
    matchedTerms: Array.from(best[1].matched).slice(0, 4),
  };
}
