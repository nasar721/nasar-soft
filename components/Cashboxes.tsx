import React, { useMemo, useState } from "react";
import type { Account, JournalHeader, JournalLine, Summary, TransactionType } from "../types.ts";

interface CashboxesProps {
  accounts: Account[];
  headers: JournalHeader[];
  lines: JournalLine[];
  summary: Summary;
  onQuickAdd: (type: TransactionType) => void;
}

const CASH_ACCOUNT_IDS = new Set(["acc_cash", "acc_bank", "acc_wallet", "acc_card"]);

const Cashboxes: React.FC<CashboxesProps> = ({ accounts, headers, lines, summary, onQuickAdd }) => {
  const [selectedAccountId, setSelectedAccountId] = useState("all");
  const accountBalances = useMemo(() => new Map(
    summary.assets.map(asset => [asset.name, asset.balance])
  ), [summary.assets]);

  const cashAccounts = accounts.filter(account => CASH_ACCOUNT_IDS.has(account.id));
  const balances = cashAccounts.map(account => ({
    account,
    balance: summary.assets.find(asset => asset.name === account.name)?.balance ?? 0,
  }));
  const total = balances.reduce((sum, item) => sum + item.balance, 0);

  const headerMap = useMemo(() => new Map(headers.map(header => [header.id, header])), [headers]);
  const movements = useMemo(() => lines
    .filter(line => CASH_ACCOUNT_IDS.has(line.accountId))
    .filter(line => selectedAccountId === "all" || line.accountId === selectedAccountId)
    .map(line => ({ line, header: headerMap.get(line.headerId) }))
    .filter(item => item.header)
    .sort((a,b) => new Date(b.header!.date).getTime() - new Date(a.header!.date).getTime())
    .slice(0, 100), [lines, headerMap, selectedAccountId]);

  const labelFor = (accountId: string) => accounts.find(account => account.id === accountId)?.name ?? "حساب نقدي";

  return (
    <div className="space-y-6 pb-8">
      <header className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-black text-slate-900">الصناديق والحسابات النقدية</h2>
          <p className="mt-1 text-xs text-slate-500">أرصدة الخزينة والبنك والمحافظ والبطاقات من دفتر الأستاذ مباشرة.</p>
        </div>
        <div className="flex flex-wrap gap-2">
          <button onClick={() => onQuickAdd(TransactionType.INCOME)} className="min-h-10 rounded-xl bg-emerald-600 px-4 text-xs font-bold text-white">سند قبض</button>
          <button onClick={() => onQuickAdd(TransactionType.EXPENSE)} className="min-h-10 rounded-xl bg-rose-600 px-4 text-xs font-bold text-white">سند صرف</button>
          <button onClick={() => onQuickAdd(TransactionType.TRANSFER)} className="min-h-10 rounded-xl bg-blue-600 px-4 text-xs font-bold text-white">تحويل داخلي</button>
        </div>
      </header>

      <section className="rounded-3xl bg-slate-900 p-6 text-white">
        <p className="text-xs font-bold text-slate-300">إجمالي أرصدة الحسابات النقدية</p>
        <p className="mt-2 text-3xl font-black tabular-nums">{total.toLocaleString("ar-EG", { maximumFractionDigits: 2 })}</p>
        <p className="mt-1 text-[10px] text-slate-400">وفق العملة الأساسية المسجلة في دفتر الأستاذ</p>
      </section>

      <section className="grid grid-cols-1 gap-3 sm:grid-cols-2">
        {balances.map(({account, balance}) => (
          <button key={account.id} onClick={() => setSelectedAccountId(selectedAccountId === account.id ? "all" : account.id)}
            className={`rounded-2xl border p-5 text-right transition-colors ${selectedAccountId === account.id ? "border-blue-500 bg-blue-50" : "border-slate-200 bg-white"}`}>
            <p className="text-xs font-bold text-slate-500">{account.name}</p>
            <p className={`mt-2 text-2xl font-black tabular-nums ${balance < 0 ? "text-rose-600" : "text-slate-900"}`}>{balance.toLocaleString("ar-EG", {maximumFractionDigits:2})}</p>
            <p className="mt-2 text-[10px] text-slate-400">{selectedAccountId === account.id ? "اضغط لعرض كل الحسابات" : "اضغط لعرض كشف الحساب"}</p>
          </button>
        ))}
      </section>

      <section className="overflow-hidden rounded-2xl border border-slate-200 bg-white">
        <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-100 p-4">
          <h3 className="text-sm font-black text-slate-800">كشف حركة الصناديق</h3>
          <select value={selectedAccountId} onChange={event => setSelectedAccountId(event.target.value)} className="min-h-9 rounded-lg border border-slate-200 bg-slate-50 px-2 text-xs">
            <option value="all">كل الحسابات</option>
            {cashAccounts.map(account => <option key={account.id} value={account.id}>{account.name}</option>)}
          </select>
        </div>
        {movements.length === 0 ? (
          <p className="p-8 text-center text-xs text-slate-400">لا توجد حركات مسجلة لهذه الحسابات.</p>
        ) : (
          <div className="divide-y divide-slate-100">
            {movements.map(({line,header}) => {
              const isIn = line.debit > 0;
              return <div key={line.id} className="flex items-center justify-between gap-3 p-4">
                <div className="min-w-0">
                  <p className="truncate text-xs font-bold text-slate-800">{header!.description || line.note || "حركة نقدية"}</p>
                  <p className="mt-1 text-[10px] text-slate-400">{labelFor(line.accountId)} · {new Date(header!.date).toLocaleDateString("ar-EG")}</p>
                </div>
                <p className={`shrink-0 text-sm font-black tabular-nums ${isIn ? "text-emerald-600" : "text-rose-600"}`}>{isIn ? "+" : "−"}{(isIn ? line.debit : line.credit).toLocaleString("ar-EG", {maximumFractionDigits:2})}</p>
              </div>;
            })}
          </div>
        )}
      </section>
      <p className="text-[10px] leading-6 text-slate-400">هذه الواجهة تعرض الحسابات النقدية الموجودة في دليل الحسابات دون إنشاء صناديق مستقلة أو تغيير ترحيلاتك السابقة. التحويل الداخلي يُسجل كقيد مدين ودائن متوازن بين حسابين.</p>
    </div>
  );
};

export default Cashboxes;
