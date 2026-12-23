
import React, { useMemo, useState } from 'react';
import { JournalHeader, JournalLine, Account, Summary, CompanySettings, Invoice } from '../types.ts';
import { computeInvoiceAging, computeMonthlyJournalTrends, filterHeadersByPeriod, type ReportPeriod } from '../lib/advancedReports.ts';
import { ChartPieIcon, TableCellsIcon, ArrowPathIcon, PrinterIcon } from '@heroicons/react/24/outline';

interface ReportsProps {
  lines: JournalLine[];
  headers: JournalHeader[];
  accounts: Account[];
  summary: Summary;
  companySettings: CompanySettings;
  invoices: Invoice[];
}

const Reports: React.FC<ReportsProps> = ({ lines, headers, accounts, summary, companySettings, invoices }) => {
  const [period, setPeriod] = useState<ReportPeriod>('all');
  const [customFrom, setCustomFrom] = useState('');
  const [customTo, setCustomTo] = useState('');
  const periodHeaders = useMemo(() => filterHeadersByPeriod(headers, period, customFrom, customTo), [headers, period, customFrom, customTo]);
  const periodHeaderIds = useMemo(() => new Set(periodHeaders.map(header => header.id)), [periodHeaders]);
  const periodLines = useMemo(() => lines.filter(line => periodHeaderIds.has(line.headerId)), [lines, periodHeaderIds]);
  const monthlyTrends = useMemo(() => computeMonthlyJournalTrends(headers, lines, accounts, 6), [headers, lines, accounts]);
  const invoiceAging = useMemo(() => computeInvoiceAging(invoices), [invoices]);
  const totalAssets = summary.assets.reduce((total, item) => total + item.balance, 0);
  const totalLiabilities = summary.liabilities.reduce((total, item) => total + item.balance, 0);
  const totalEquity = summary.equity.reduce((total, item) => total + item.balance, 0);
  const balanceDifference = totalAssets - totalLiabilities - totalEquity;

  const accountBalances = useMemo(() => {
    const balances = new Map<string, number>();
    const legacyOpeningHeaders = new Set(periodHeaders.filter(header => header.txType === 'INITIAL').map(header => header.id));
    periodLines.forEach(line => {
      // Older releases incorrectly credited opening stock to an expense account.
      // Exclude those legacy contra entries from the income statement.
      if (legacyOpeningHeaders.has(line.headerId) && line.accountId === 'acc_other_exp') return;
      const current = balances.get(line.accountId) || 0;
      balances.set(line.accountId, current + (line.debit - line.credit));
    });
    return balances;
  }, [periodLines, periodHeaders]);

  const periodIncome = accounts.filter(account => account.type === 'INCOME').reduce((sum, account) => sum - (accountBalances.get(account.id) || 0), 0);
  const periodExpense = accounts.filter(account => account.type === 'EXPENSE').reduce((sum, account) => sum + (accountBalances.get(account.id) || 0), 0);
  const periodProfit = periodIncome - periodExpense;

  const handleExportPDF = () => {
    window.print();
  };

  return (
    <div className="space-y-8 animate-in fade-in slide-in-from-bottom-4 duration-500 pb-20 print:p-0 print:space-y-4">
      <div className="flex items-center justify-between px-2 print:hidden">
        <h2 className="text-2xl font-black text-slate-800 tracking-tight">التقارير المالية</h2>
        <button 
          onClick={handleExportPDF}
          className="bg-slate-900 text-white px-5 py-2.5 rounded-2xl text-[10px] font-black flex items-center gap-2 shadow-lg active:scale-95 transition-all"
        >
          <PrinterIcon className="w-4 h-4" /> تصدير PDF
        </button>
      </div>

      <div className="flex flex-wrap items-center gap-3 rounded-2xl border border-slate-100 bg-white px-4 py-3 print:hidden">
        <label htmlFor="report-period" className="text-xs font-black text-slate-600">فترة قائمة الدخل:</label>
        <select id="report-period" value={period} onChange={event => setPeriod(event.target.value as ReportPeriod)} className="min-h-10 rounded-xl border border-slate-200 bg-slate-50 px-3 text-xs font-bold text-slate-700">
          <option value="all">كل الفترات</option>
          <option value="this_month">هذا الشهر</option>
          <option value="last_month">الشهر الماضي</option>
          <option value="last_3m">آخر 3 أشهر</option>
          <option value="this_year">هذا العام</option>
          <option value="custom">فترة مخصصة</option>
        </select>
        {period === 'custom' && <>
          <input aria-label="من تاريخ" type="date" value={customFrom} onChange={event => setCustomFrom(event.target.value)} className="min-h-10 rounded-xl border border-slate-200 bg-slate-50 px-2 text-xs" />
          <input aria-label="إلى تاريخ" type="date" value={customTo} min={customFrom || undefined} onChange={event => setCustomTo(event.target.value)} className="min-h-10 rounded-xl border border-slate-200 bg-slate-50 px-2 text-xs" />
        </>}
        <span className="text-[10px] text-slate-400">تصفية قائمة الدخل فقط؛ الميزانية تعرض الأرصدة الكلية.</span>
      </div>

      {/* Print Header */}
      <div className="hidden print:block text-center border-b pb-4 mb-6">
        <h1 className="text-2xl font-black text-slate-900">{companySettings.name}</h1>
        <p className="text-xs text-slate-500 font-bold mt-1">تقرير المركز المالي وقائمة الدخل</p>
        <p className="text-[10px] text-slate-400 mt-1">تاريخ الاستخراج: {new Date().toLocaleDateString('ar-EG')}</p>
      </div>

      {/* Income Statement (P&L) */}
      <div className="bg-white rounded-[2.5rem] p-8 border border-slate-100 shadow-sm print:shadow-none print:border print:rounded-3xl print:p-6">
        <div className="flex items-center gap-3 mb-8 print:mb-4">
          <div className="p-3 bg-emerald-50 rounded-2xl print:bg-slate-50">
            <ChartPieIcon className="w-5 h-5 text-emerald-600 print:text-slate-800" />
          </div>
          <h3 className="font-black text-slate-800">قائمة الدخل (الأرباح والخسائر)</h3>
        </div>

        <div className="space-y-4">
          <div className="pb-4 border-b border-slate-50 print:pb-2">
            <p className="text-[10px] font-black text-slate-400 uppercase tracking-widest mb-3 print:mb-1">الإيرادات</p>
            {accounts.filter(a => a.type === 'INCOME').map(acc => {
              const balance = -(accountBalances.get(acc.id) || 0); // Credit normal
              if (balance === 0) return null;
              return (
                <div key={acc.id} className="flex justify-between items-center py-2 print:py-1">
                  <span className="text-sm font-bold text-slate-600">{acc.name}</span>
                  <span className="text-sm font-black tabular-nums">{balance.toLocaleString()}</span>
                </div>
              );
            })}
          </div>

          <div className="pb-4 border-b border-slate-50 print:pb-2">
            <p className="text-[10px] font-black text-slate-400 uppercase tracking-widest mb-3 print:mb-1">المصروفات</p>
            {accounts.filter(a => a.type === 'EXPENSE').map(acc => {
              const balance = (accountBalances.get(acc.id) || 0); // Debit normal
              if (balance === 0) return null;
              return (
                <div key={acc.id} className="flex justify-between items-center py-2 print:py-1">
                  <span className="text-sm font-bold text-slate-600">{acc.name}</span>
                  <span className="text-sm font-black tabular-nums text-rose-500 print:text-slate-900">{balance.toLocaleString()}</span>
                </div>
              );
            })}
          </div>

          <div className="pt-4 flex justify-between items-center print:pt-2">
            <span className="text-base font-black text-slate-800">صافي الربح التشغيلي</span>
            <span className={`text-xl font-black tabular-nums ${periodProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'} print:text-slate-900`}>
              {periodProfit.toLocaleString()}
            </span>
          </div>
        </div>
      </div>

      <div className="grid grid-cols-1 gap-6 lg:grid-cols-2 print:grid-cols-2">
        <section className="rounded-[2rem] border border-slate-100 bg-white p-6 shadow-sm print:break-inside-avoid">
          <h3 className="mb-4 text-sm font-black text-slate-800">اتجاه الإيرادات والمصروفات — آخر 6 أشهر</h3>
          <div className="space-y-3">
            {monthlyTrends.map(point => (
              <div key={point.key} className="grid grid-cols-[4.5rem_1fr] items-center gap-3 text-xs">
                <span className="font-bold text-slate-500">{point.label}</span>
                <div className="space-y-1">
                  <div className="flex items-center justify-between gap-2"><span className="text-emerald-700">إيراد</span><strong className="tabular-nums">{point.income.toLocaleString()}</strong></div>
                  <div className="h-1.5 overflow-hidden rounded-full bg-slate-100"><div className="h-full rounded-full bg-emerald-500" style={{ width: `${Math.min(100, Math.max(0, point.income / Math.max(1, ...monthlyTrends.map(item => item.income)) * 100))}%` }} /></div>
                  <div className="flex items-center justify-between gap-2"><span className="text-rose-700">مصروف</span><strong className="tabular-nums">{point.expense.toLocaleString()}</strong></div>
                  <div className="h-1.5 overflow-hidden rounded-full bg-slate-100"><div className="h-full rounded-full bg-rose-500" style={{ width: `${Math.min(100, Math.max(0, point.expense / Math.max(1, ...monthlyTrends.map(item => item.expense)) * 100))}%` }} /></div>
                  <div className="text-[10px] font-black text-slate-600">الصافي: {point.profit.toLocaleString()}</div>
                </div>
              </div>
            ))}
          </div>
        </section>

        <section className="rounded-[2rem] border border-slate-100 bg-white p-6 shadow-sm print:break-inside-avoid">
          <h3 className="mb-1 text-sm font-black text-slate-800">أعمار الديون حسب تاريخ الفاتورة</h3>
          <p className="mb-4 text-[10px] text-slate-400">التصنيف بحسب عمر الفاتورة؛ لا يتوفر تاريخ استحقاق مستقل في سجل الفواتير الحالي.</p>
          <div className="mb-4 grid grid-cols-2 gap-3">
            <div className="rounded-xl bg-emerald-50 p-3"><p className="text-[10px] font-bold text-emerald-700">ذمم العملاء</p><p className="mt-1 text-lg font-black tabular-nums text-emerald-800">{invoiceAging.totalReceivable.toLocaleString()}</p></div>
            <div className="rounded-xl bg-amber-50 p-3"><p className="text-[10px] font-bold text-amber-700">ذمم الموردين</p><p className="mt-1 text-lg font-black tabular-nums text-amber-800">{invoiceAging.totalPayable.toLocaleString()}</p></div>
          </div>
          <div className="space-y-2">
            {invoiceAging.buckets.map(bucket => (
              <div key={bucket.key} className="grid grid-cols-[1fr_auto_auto] items-center gap-3 border-b border-slate-50 py-2 text-xs">
                <span className="font-bold text-slate-600">{bucket.label}</span>
                <span className="text-emerald-700">عملاء: {bucket.receivable.toLocaleString()} <small>({bucket.receivableCount})</small></span>
                <span className="text-amber-700">موردون: {bucket.payable.toLocaleString()} <small>({bucket.payableCount})</small></span>
              </div>
            ))}
          </div>
        </section>
      </div>

      {/* Balance Sheet */}
      <div className="bg-slate-900 rounded-[2.5rem] p-8 text-white shadow-xl relative overflow-hidden print:bg-white print:text-slate-900 print:shadow-none print:border print:rounded-3xl print:p-6">
        <div className="absolute top-0 right-0 w-32 h-32 bg-blue-500/10 rounded-full blur-3xl print:hidden"></div>
        <div className="flex items-center gap-3 mb-8 relative z-10 print:mb-4">
          <div className="p-3 bg-white/10 rounded-2xl print:bg-slate-50">
            <TableCellsIcon className="w-5 h-5 text-blue-400 print:text-slate-800" />
          </div>
          <h3 className="font-black">الميزانية العمومية (المركز المالي)</h3>
        </div>

        <div className="space-y-6 relative z-10 print:space-y-3">
          <div>
            <p className="text-[9px] font-black text-slate-400 uppercase tracking-widest mb-3 print:mb-1">الأصول (الموجودات)</p>
            {summary.assets.map((asset, i) => (
              <div key={i} className="flex justify-between py-1.5 print:py-1">
                <span className="text-xs text-slate-300 print:text-slate-600">{asset.name}</span>
                <span className="text-xs font-black tabular-nums">{asset.balance.toLocaleString()}</span>
              </div>
            ))}
          </div>

          <div className="pt-4 border-t border-white/10 print:border-slate-100 print:pt-2">
            <p className="text-[9px] font-black text-slate-400 uppercase tracking-widest mb-3 print:mb-1">الخصوم</p>
            {summary.liabilities.map((liability, index) => (
              <div key={index} className="flex justify-between py-1.5 print:py-1">
                <span className="text-xs text-slate-300 print:text-slate-600">{liability.name}</span>
                <span className="text-xs font-black tabular-nums">{liability.balance.toLocaleString()}</span>
              </div>
            ))}
            <div className="flex justify-between py-1.5 print:py-1 border-t border-white/10 print:border-slate-100 mt-2 pt-2">
              <span className="text-xs font-black text-slate-200 print:text-slate-800">إجمالي الخصوم</span>
              <span className="text-xs font-black tabular-nums">
                {summary.liabilities.reduce((total, item) => total + item.balance, 0).toLocaleString()}
              </span>
            </div>
          </div>

          <div className="pt-4 border-t border-white/10 print:border-slate-100 print:pt-2">
            <p className="text-[9px] font-black text-slate-400 uppercase tracking-widest mb-3 print:mb-1">حقوق الملكية والأرصدة الافتتاحية والأرباح المحتجزة</p>
            {summary.equity.length > 0 ? summary.equity.map((item, index) => (
              <div key={index} className="flex justify-between py-1.5 print:py-1">
                <span className="text-xs text-slate-300 print:text-slate-600">{item.name}</span>
                <span className="text-xs font-black tabular-nums">{item.balance.toLocaleString()}</span>
              </div>
            )) : (
              <p className="text-xs text-slate-400 print:text-slate-500">لا توجد أرصدة حقوق ملكية أو أرباح محتجزة مسجلة.</p>
            )}
          </div>

          <div className="pt-4 border-t border-white/10 print:border-slate-100 print:pt-2 space-y-2">
            <div className="flex justify-between items-center">
              <span className="text-xs font-black text-slate-300 print:text-slate-700">إجمالي حقوق الملكية</span>
              <span className="text-xs font-black tabular-nums">{totalEquity.toLocaleString()}</span>
            </div>
            <div className="flex justify-between items-center">
              <span className="text-xs font-black text-blue-400 print:text-slate-900">إجمالي الأصول</span>
              <span className="text-lg font-black tabular-nums text-white print:text-slate-900">{totalAssets.toLocaleString()}</span>
            </div>
            <div className="flex justify-between items-center">
              <span className="text-xs font-black text-slate-300 print:text-slate-700">الخصوم + حقوق الملكية</span>
              <span className="text-xs font-black tabular-nums">{(totalLiabilities + totalEquity).toLocaleString()}</span>
            </div>
            <div className="flex justify-between items-center border-t border-white/10 print:border-slate-200 pt-2">
              <span className="text-xs font-black text-slate-200 print:text-slate-800">فرق الميزانية</span>
              <span className={`text-xs font-black tabular-nums ${Math.abs(balanceDifference) <= 0.01 ? 'text-emerald-400 print:text-slate-900' : 'text-amber-300 print:text-slate-900'}`}>
                {balanceDifference.toLocaleString()}
                {Math.abs(balanceDifference) <= 0.01 ? ' — متوازن' : ' — يحتاج مراجعة'}
              </span>
            </div>
          </div>
        </div>
      </div>

      <div className="text-center p-6 border-2 border-dashed border-slate-100 rounded-[2rem] print:hidden">
        <ArrowPathIcon className="w-6 h-6 mx-auto mb-2 text-slate-300" />
        <p className="text-[10px] text-slate-400 font-bold">يتم تحديث التقارير لحظياً مع كل قيد محاسبي جديد</p>
      </div>

      {/* Print Footer */}
      <div className="hidden print:block pt-20 text-center">
        <div className="grid grid-cols-2 gap-20">
          <div className="border-t border-slate-300 pt-2">
            <p className="text-[10px] font-black text-slate-400 uppercase">توقيع المحاسب</p>
          </div>
          <div className="border-t border-slate-300 pt-2">
            <p className="text-[10px] font-black text-slate-400 uppercase">ختم المؤسسة</p>
          </div>
        </div>
      </div>
    </div>
  );
};

export default Reports;
