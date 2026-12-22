
import React, { useState, useEffect, useMemo } from 'react';
import { Account, JournalHeader, JournalLine, Summary, TransactionType, Transaction, InventoryItem, Employee, Invoice, Party, CompanySettings } from './types.ts';
import Dashboard from './components/Dashboard.tsx';
import TransactionForm from './components/TransactionForm.tsx';
import TransactionList from './components/TransactionList.tsx';
import Reports from './components/Reports.tsx';
import Cashboxes from './components/Cashboxes.tsx';
import InvoiceModule from './components/InvoiceModule.tsx';
import Warehouse from './components/Warehouse.tsx';
import HR from './components/HR.tsx';
import Parties from './components/Parties.tsx';
import Header from './components/Header.tsx';
import Settings from './components/Settings.tsx';
import InventoryReport from './components/InventoryReport.tsx';
import BackupRestore from './components/BackupRestore.tsx';
import { loadAppData, saveAppData } from './lib/storage.ts';
import { 
  HomeIcon, ShoppingBagIcon, CubeIcon, 
  ChartBarIcon, IdentificationIcon, ListBulletIcon, 
  PlusIcon, ArrowUpIcon, ArrowDownIcon, 
  Cog6ToothIcon, BeakerIcon, ArrowDownTrayIcon, BanknotesIcon as VaultIcon
} from '@heroicons/react/24/outline';

const DEFAULT_ACCOUNTS: Account[] = [
  { id: 'acc_cash', name: 'نقدًا (الخزينة)', type: 'ASSET' },
  { id: 'acc_bank', name: 'بنك / تحويل', type: 'ASSET' },
  { id: 'acc_wallet', name: 'محفظة إلكترونية', type: 'ASSET' },
  { id: 'acc_card', name: 'تسويات البطاقات', type: 'ASSET' },
  { id: 'acc_sales', name: 'مبيعات', type: 'INCOME' },
  { id: 'acc_other_income', name: 'إيرادات أخرى', type: 'INCOME' },
  { id: 'acc_opening_equity', name: 'رأس المال / الأرصدة الافتتاحية', type: 'EQUITY' },
  { id: 'acc_inventory', name: 'المخزون', type: 'ASSET' },
  { id: 'acc_receivable', name: 'العملاء (ذمم مدينة)', type: 'ASSET' },
  { id: 'acc_payable', name: 'الموردون (ذمم دائنة)', type: 'LIABILITY' },
  { id: 'acc_cost_sales', name: 'تكلفة المبيعات', type: 'EXPENSE' },
  { id: 'acc_vat_out', name: 'ضريبة مخرجات (VAT)', type: 'LIABILITY' },
  { id: 'acc_vat_in', name: 'ضريبة مدخلات (VAT)', type: 'ASSET' },
  { id: 'acc_purchases', name: 'مشتريات', type: 'EXPENSE' },
  { id: 'acc_other_exp', name: 'أخرى', type: 'EXPENSE' },
];

const validateJournalEntry = (entryLines: JournalLine[]): string | null => {
  if (entryLines.length < 2) return 'القيد المحاسبي غير مكتمل.';
  let debitTotal = 0;
  let creditTotal = 0;
  for (const line of entryLines) {
    if (!Number.isFinite(line.debit) || !Number.isFinite(line.credit) ||
      line.debit < 0 || line.credit < 0 ||
      (line.debit > 0 && line.credit > 0) ||
      (!line.debit && !line.credit) || !line.accountId || !line.headerId) {
      return 'يحتوي القيد على مبلغ أو حساب غير صالح.';
    }
    debitTotal += line.debit;
    creditTotal += line.credit;
  }
  return Math.abs(debitTotal - creditTotal) > 0.005
    ? `القيد غير متوازن. المدين: ${debitTotal.toFixed(2)}، الدائن: ${creditTotal.toFixed(2)}.`
    : null;
};

const DEFAULT_SETTINGS: CompanySettings = {
  name: 'Nasser Soft',
  address: 'شارع العمل، القاهرة',
  phone: '01000000000',
  taxNumber: '000-000-000',
  footerNote: 'شكراً لتعاملكم معنا!',
  termsAndConditions: 'البضاعة المباعة لا ترد ولا تستبدل بعد 14 يومًا.',
  primaryColor: '#2563eb', 
  showLogo: true,
  showTaxNumber: true,
  showAddress: true,
  defaultTaxRate: 14,
};

const App: React.FC = () => {
  type Tab = 'dashboard' | 'cashier' | 'warehouse' | 'hr' | 'reports' | 'inventory_report' | 'parties' | 'transactions' | 'add' | 'settings' | 'backup' | 'cashboxes';
  const [activeTab, setActiveTab] = useState<Tab>('dashboard');
  const [isFabOpen, setIsFabOpen] = useState(false);
  const [preselectedType, setPreselectedType] = useState<TransactionType>(TransactionType.EXPENSE);

  const [accounts] = useState<Account[]>(DEFAULT_ACCOUNTS);
  const [headers, setHeaders] = useState<JournalHeader[]>([]);
  const [lines, setLines] = useState<JournalLine[]>([]);
  const [inventory, setInventory] = useState<InventoryItem[]>([]);
  const [employees, setEmployees] = useState<Employee[]>([]);
  const [parties, setParties] = useState<Party[]>([]);
  const [invoices, setInvoices] = useState<Invoice[]>([]);
  const [companySettings, setCompanySettings] = useState<CompanySettings>(DEFAULT_SETTINGS);
  const [storageReady, setStorageReady] = useState(false);
  const [storageBackend, setStorageBackend] = useState<'indexeddb' | 'localstorage'>('indexeddb');

  useEffect(() => {
    let active = true;
    loadAppData({
      headers: [], lines: [], inventory: [], employees: [], parties: [],
      invoices: [], companySettings: DEFAULT_SETTINGS
    }).then(({ data, backend }) => {
      if (!active) return;
      setHeaders(data.headers);
      setLines(data.lines);
      setInventory(data.inventory);
      setEmployees(data.employees);
      setParties(data.parties);
      setInvoices(data.invoices);
      setCompanySettings({ ...DEFAULT_SETTINGS, ...data.companySettings });
      setStorageBackend(backend);
      setStorageReady(true);
    }).catch(error => {
      console.error('تعذر تحميل البيانات المحلية:', error);
      if (active) setStorageReady(true);
    });
    return () => { active = false; };
  }, []);

  useEffect(() => {
    if (!storageReady) return;
    const data = { headers, lines, inventory, employees, parties, invoices, companySettings };
    let cancelled = false;
    saveAppData(data).then(backend => {
      if (!cancelled) setStorageBackend(backend);
    }).catch(error => {
      console.error('تعذر حفظ البيانات محلياً:', error);
    });
    return () => { cancelled = true; };
  }, [storageReady, headers, lines, inventory, employees, parties, invoices, companySettings]);

  const summary: Summary = useMemo(() => {
    let totalIncome = 0;
    let totalExpense = 0;
    const accountMap = new Map<string, Account>(accounts.map(a => [a.id, a]));
    const assetBalances = new Map<string, number>();

    accounts.filter(a => a.type === 'ASSET').forEach(a => assetBalances.set(a.id, 0));

    const headerMap = new Map(headers.map(header => [header.id, header]));
    let legacyOpeningEquity = 0;
    const liabilityBalances = new Map<string, number>();
    const equityBalances = new Map<string, number>();
    accounts.filter(account => account.type === 'LIABILITY').forEach(account => liabilityBalances.set(account.id, 0));
    accounts.filter(account => account.type === 'EQUITY').forEach(account => equityBalances.set(account.id, 0));

    lines.forEach(line => {
      const acc = accountMap.get(line.accountId);
      if (!acc) return;
      const header = headerMap.get(line.headerId);
      const isLegacyOpeningOffset = header?.txType === 'INITIAL' && line.accountId === 'acc_other_exp';
      if (isLegacyOpeningOffset) {
        legacyOpeningEquity += line.credit - line.debit;
        return;
      }
      if (acc.type === 'INCOME') totalIncome += (line.credit - line.debit);
      else if (acc.type === 'EXPENSE') totalExpense += (line.debit - line.credit);
      else if (acc.type === 'ASSET') {
        assetBalances.set(acc.id, (assetBalances.get(acc.id) || 0) + line.debit - line.credit);
      } else if (acc.type === 'LIABILITY') {
        liabilityBalances.set(acc.id, (liabilityBalances.get(acc.id) || 0) + line.credit - line.debit);
      } else if (acc.type === 'EQUITY') {
        equityBalances.set(acc.id, (equityBalances.get(acc.id) || 0) + line.credit - line.debit);
      }
    });

    let totalReceivables = 0;
    let totalPayables = 0;

    parties.forEach(p => {
      const pHeaders = headers.filter(h => h.partyId === p.id);
      let pDebit = 0;
      let pCredit = 0;
      const controlAccountId = p.type === 'CUSTOMER' ? 'acc_receivable' : 'acc_payable';
      pHeaders.forEach(h => {
        lines.filter(l => l.headerId === h.id && l.accountId === controlAccountId).forEach(l => {
          pDebit += l.debit;
          pCredit += l.credit;
        });
      });

      const balance = p.type === 'CUSTOMER'
        ? p.initialBalance + (pDebit - pCredit)
        : p.initialBalance + (pCredit - pDebit);

      if (p.type === 'CUSTOMER' && balance > 0) totalReceivables += balance;
      if (p.type === 'SUPPLIER' && balance > 0) totalPayables += balance;
    });

    return {
      totalIncome, totalExpense,
      netProfit: totalIncome - totalExpense,
      assets: Array.from(assetBalances.entries()).map(([id, balance]) => ({
        name: accountMap.get(id)?.name || 'حساب',
        // Customer control-account balance already contains invoice journal lines.
        // Replace it with the party ledger total (including opening balances)
        // instead of adding the same receivables a second time.
        balance: id === 'acc_receivable' ? totalReceivables : balance
      })),
      liabilities: [
        ...accounts
          .filter(account => account.type === 'LIABILITY' && account.id !== 'acc_payable')
          .map(account => ({ name: account.name, balance: liabilityBalances.get(account.id) || 0 })),
        { name: 'ديون للموردين', balance: totalPayables }
      ],
      equity: [
        ...accounts.filter(account => account.type === 'EQUITY')
          .map(account => ({ name: account.name, balance: equityBalances.get(account.id) || 0 })),
        ...(legacyOpeningEquity !== 0
          ? [{ name: 'أرصدة افتتاحية قديمة (مُعاد تصنيفها)', balance: legacyOpeningEquity }]
          : []),
        ...(totalIncome - totalExpense !== 0
          ? [{ name: 'أرباح الفترة المحتجزة', balance: totalIncome - totalExpense }]
          : [])
      ]
    };
  }, [lines, accounts, parties, headers]);

  const handleCreateInvoice = (newInvoice: Invoice): boolean => {
    const invoiceAmounts = [newInvoice.subtotal, newInvoice.totalDiscount, newInvoice.totalTax, newInvoice.total, newInvoice.paidAmount];
    if (invoiceAmounts.some(value => !Number.isFinite(value) || value < 0) ||
        newInvoice.total <= 0 || newInvoice.totalDiscount > newInvoice.subtotal ||
        Math.abs(newInvoice.total - (newInvoice.subtotal - newInvoice.totalDiscount + newInvoice.totalTax)) > 0.005 ||
        !Array.isArray(newInvoice.items) || newInvoice.items.length === 0 ||
        newInvoice.items.some(item => !Number.isFinite(item.quantity) || item.quantity <= 0 ||
          !Number.isFinite(item.price) || item.price < 0 || !Number.isFinite(item.discount) ||
          item.discount < 0 || !Number.isFinite(item.taxAmount) || item.taxAmount < 0)) {
      alert('بيانات الفاتورة أو إجمالياتها غير صحيحة؛ لم يتم حفظها.');
      return false;
    }
    if (!Number.isFinite(newInvoice.paidAmount) || newInvoice.paidAmount < 0 || newInvoice.paidAmount > newInvoice.total) {
      alert('المبلغ المدفوع يجب أن يكون بين صفر وإجمالي الفاتورة.');
      return false;
    }
    const missingProduct = newInvoice.items.find(item => !inventory.some(row => row.id === item.productId));
    if (missingProduct) {
      alert(`المنتج غير موجود في المخزون: ${missingProduct.name}`);
      return false;
    }
    if (newInvoice.type === 'SALE') {
      const insufficient = newInvoice.items.find(item => {
        const product = inventory.find(row => row.id === item.productId);
        return !product || product.quantity < item.quantity;
      });
      if (insufficient) {
        const product = inventory.find(row => row.id === insufficient.productId);
        alert(product ? `الكمية المتاحة من ${product.name} هي ${product.quantity} فقط.` : 'يوجد منتج غير موجود في المخزون.');
      return false;
    }
    }
    newInvoice.balanceAmount = Math.max(0, newInvoice.total - newInvoice.paidAmount);
    const headerId = `h_inv_${newInvoice.id}`;
    
    let currentPartyId = newInvoice.partyId;
    if (!currentPartyId) {
      const partyObj: Party = {
        id: `p_${Date.now()}`,
        name: newInvoice.partyName,
        type: newInvoice.type === 'SALE' ? 'CUSTOMER' : 'SUPPLIER',
        phone: '',
        initialBalance: 0
      };
      currentPartyId = partyObj.id;
      newInvoice.partyId = currentPartyId;
    }

    const header: JournalHeader = {
      id: headerId,
      date: newInvoice.date,
      description: `فاتورة ${newInvoice.type === 'SALE' ? 'مبيعات' : 'مشتريات'} #${newInvoice.number}`,
      txType: newInvoice.type,
      partyId: currentPartyId,
      invoiceId: newInvoice.id
    };

    const newLines: JournalLine[] = [];
    const updatedInventory = [...inventory];

    if (newInvoice.type === 'SALE') {
      if (newInvoice.paidAmount > 0) {
        newLines.push({ id: `${headerId}_l1`, headerId, accountId: 'acc_cash', debit: newInvoice.paidAmount, credit: 0, note: 'المسدد من الفاتورة' });
      }
      if (newInvoice.balanceAmount > 0) {
        newLines.push({ id: `${headerId}_receivable`, headerId, accountId: 'acc_receivable', debit: newInvoice.balanceAmount, credit: 0, note: 'المتبقي على العميل' });
      }
      newLines.push({ id: `${headerId}_l2`, headerId, accountId: 'acc_sales', debit: 0, credit: newInvoice.subtotal - newInvoice.totalDiscount, note: 'صافي المبيعات' });
      if (newInvoice.totalTax > 0) {
        newLines.push({ id: `${headerId}_l3`, headerId, accountId: 'acc_vat_out', debit: 0, credit: newInvoice.totalTax, note: 'ضريبة مخرجات' });
      }

      let totalCost = 0;
      newInvoice.items.forEach(item => {
        const p = updatedInventory.find(inv => inv.id === item.productId);
        if (!p) throw new Error(`المنتج غير موجود في المخزون: ${item.name}`);
        if (p.quantity < item.quantity) throw new Error(`الكمية غير كافية للمنتج ${p.name}. المتاح: ${p.quantity}`);
        p.quantity -= item.quantity;
        totalCost += (p.cost * item.quantity);
      });
      newLines.push({ id: `${headerId}_cogs`, headerId, accountId: 'acc_cost_sales', debit: totalCost, credit: 0, note: 'تكلفة بضاعة مباعة' });
      newLines.push({ id: `${headerId}_inv`, headerId, accountId: 'acc_inventory', debit: 0, credit: totalCost, note: 'صرف من المخزن' });

    } else {
      newLines.push({ id: `${headerId}_l1`, headerId, accountId: 'acc_inventory', debit: newInvoice.subtotal - newInvoice.totalDiscount, credit: 0, note: 'دخول مخزن' });
      if (newInvoice.totalTax > 0) {
        newLines.push({ id: `${headerId}_l2`, headerId, accountId: 'acc_vat_in', debit: newInvoice.totalTax, credit: 0, note: 'ضريبة مدخلات' });
      }
      if (newInvoice.paidAmount > 0) {
        newLines.push({ id: `${headerId}_l3`, headerId, accountId: 'acc_cash', debit: 0, credit: newInvoice.paidAmount, note: 'المسدد للمورد' });
      }
      if (newInvoice.balanceAmount > 0) {
        newLines.push({ id: `${headerId}_payable`, headerId, accountId: 'acc_payable', debit: 0, credit: newInvoice.balanceAmount, note: 'المتبقي للمورد' });
      }

      newInvoice.items.forEach(item => {
        const p = updatedInventory.find(inv => inv.id === item.productId);
        if (p) {
          const currentVal = p.quantity * p.cost;
          const newVal = item.quantity * item.price;
          p.quantity += item.quantity;
          p.cost = (currentVal + newVal) / p.quantity;
        }
      });
    }

    const postedLines = newLines.filter(line => line.debit > 0 || line.credit > 0);
    const journalError = validateJournalEntry(postedLines);
    if (journalError) {
      alert(journalError + ' لم تُحفظ الفاتورة ولم تتغير بيانات المخزون.');
      return false;
    }
    if (!parties.some(party => party.id === currentPartyId)) {
      setParties(prev => [...prev, {
        id: currentPartyId!, name: newInvoice.partyName,
        type: newInvoice.type === 'SALE' ? 'CUSTOMER' : 'SUPPLIER',
        phone: '', initialBalance: 0
      }]);
    }
    setHeaders(prev => [header, ...prev]);
    setLines(prev => [...prev, ...postedLines]);
    setInventory(updatedInventory);
    setInvoices(prev => [newInvoice, ...prev]);
    setActiveTab('transactions');
    return true;
  };

  const handleAddItemToWarehouse = (item: Omit<InventoryItem, 'id'>, supplierId?: string) => {
    if (!item.name.trim() || ![item.price, item.cost, item.quantity].every(Number.isFinite) || item.price < 0 || item.cost < 0 || item.quantity < 0 || !Number.isFinite(item.quantity * item.cost)) {
      alert('تحقق من اسم المنتج والسعر والتكلفة والكمية؛ يجب أن تكون القيم أرقاماً غير سالبة.');
      return;
    }
    const itemId = `item_${Date.now()}`;
    const newItem: InventoryItem = { ...item, id: itemId };

    if (newItem.quantity > 0 && newItem.cost > 0) {
      const headerId = `h_open_${itemId}`;
      const header: JournalHeader = {
        id: headerId,
        date: new Date().toISOString(),
        description: `رصيد افتتاحي منتج: ${newItem.name}`,
        txType: 'INITIAL',
        partyId: supplierId
      };
      const totalCost = newItem.quantity * newItem.cost;
      const newLines: JournalLine[] = [
        { id: `${headerId}_l1`, headerId, accountId: 'acc_inventory', debit: totalCost, credit: 0, note: 'جرد مخزني' },
        { id: `${headerId}_l2`, headerId, accountId: 'acc_opening_equity', debit: 0, credit: totalCost, note: 'رأس المال الافتتاحي للمخزون' }
      ];
      const journalError = validateJournalEntry(newLines);
      if (journalError) { alert(journalError); return; }
      setHeaders(prev => [header, ...prev]);
      setLines(prev => [...prev, ...newLines]);
    }
    setInventory(prev => [...prev, newItem]);
  };

  const handleQuickAdd = (type: TransactionType) => {
    setPreselectedType(type);
    setActiveTab('add');
    setIsFabOpen(false);
  };

  const addTransaction = (data: Omit<Transaction, 'id' | 'date'>) => {
    if (!Number.isFinite(data.amount) || data.amount <= 0 || !data.description.trim()) {
      alert('أدخل مبلغاً صحيحاً أكبر من صفر وبياناً للعملية.');
      return;
    }
    const accountIds: Record<string, string> = {
      'نقدًا (الخزينة)': 'acc_cash',
      'بنك / تحويل': 'acc_bank',
      'محفظة إلكترونية': 'acc_wallet',
      'بطاقة / تسويات': 'acc_card'
    };
    const headerId = `h_${Date.now()}`;
    const header: JournalHeader = {
      id: headerId,
      date: new Date().toISOString(),
      description: data.description.trim(),
      txType: data.type === TransactionType.TRANSFER ? 'TRANSFER' : data.type
    };
    let newLines: JournalLine[];
    if (data.type === TransactionType.TRANSFER) {
      const sourceAccountId = accountIds[data.method];
      const destinationAccountId = accountIds[data.category];
      if (!sourceAccountId || !destinationAccountId || sourceAccountId === destinationAccountId) {
        alert('اختر صندوقاً أو حساباً مختلفاً للتحويل منه وإليه.');
        return;
      }
      newLines = [
        { id: `${headerId}_out`, headerId, accountId: sourceAccountId, debit: 0, credit: data.amount, note: 'تحويل صادر' },
        { id: `${headerId}_in`, headerId, accountId: destinationAccountId, debit: data.amount, credit: 0, note: 'تحويل وارد' }
      ];
    } else {
      const assetAccountId = accountIds[data.method];
      if (!assetAccountId) {
        alert('طريقة الدفع المحددة غير معروفة.');
        return;
      }
      const categoryAccountId = data.type === TransactionType.INCOME
        ? (data.category === 'مبيعات' ? 'acc_sales' : 'acc_other_income')
        : (data.category === 'مشتريات' ? 'acc_purchases' : 'acc_other_exp');
      newLines = [
        { id: `${headerId}_l1`, headerId, accountId: assetAccountId, debit: data.type === TransactionType.INCOME ? data.amount : 0, credit: data.type === TransactionType.EXPENSE ? data.amount : 0 },
        { id: `${headerId}_l2`, headerId, accountId: categoryAccountId, debit: data.type === TransactionType.EXPENSE ? data.amount : 0, credit: data.type === TransactionType.INCOME ? data.amount : 0 }
      ];
    }
    const journalError = validateJournalEntry(newLines);
    if (journalError) { alert(journalError); return; }
    setHeaders(prev => [header, ...prev]);
    setLines(prev => [...prev, ...newLines]);
    setActiveTab('transactions');
  };

  const handleUpdateParty = (updatedParty: Party) => {
    setParties(prev => prev.map(p => p.id === updatedParty.id ? updatedParty : p));
  };

  const handleDeleteParty = (partyId: string) => {
    const hasTransactions = headers.some(h => h.partyId === partyId);
    if (hasTransactions) {
      alert("لا يمكن حذف طرف مرتبط بعمليات مالية. قم بحذف العمليات أولاً.");
      return;
    }
    setParties(prev => prev.filter(p => p.id !== partyId));
  };

  return (
    <div className="flex flex-col min-h-screen bg-[#FDFDFD] pb-32 font-['Cairo'] antialiased">
      <Header />
      <main className="flex-1 p-5 max-w-lg mx-auto w-full relative">
        <div role="status" className="mb-3 rounded-xl border border-slate-100 bg-white px-3 py-2 text-[11px] font-bold text-slate-500">
          {!storageReady
            ? 'جارٍ تحميل قاعدة البيانات المحلية...'
            : storageBackend === 'indexeddb'
              ? '✓ التخزين المحلي النشط: IndexedDB'
              : 'تنبيه: التخزين الاحتياطي عبر مساحة المتصفح المحلية'}
        </div>
        {activeTab === 'dashboard' && <Dashboard summary={summary} headers={headers} lines={lines} accounts={accounts} onQuickAction={handleQuickAdd} />}
        {activeTab === 'cashier' && (
          <InvoiceModule 
            inventory={inventory} 
            parties={parties} 
            invoices={invoices} 
            onSaveInvoice={handleCreateInvoice} 
            companySettings={companySettings} 
            onUpdateSettings={setCompanySettings}
          />
        )}
        {activeTab === 'warehouse' && <Warehouse inventory={inventory} parties={parties} onAddItem={handleAddItemToWarehouse} />}
        {activeTab === 'parties' && (
          <Parties 
            parties={parties} 
            lines={lines} 
            headers={headers} 
            onAdd={(p) => setParties(prev => [...prev, { ...p, id: `p_${Date.now()}` }])} 
            onUpdate={handleUpdateParty} 
            onDelete={handleDeleteParty}
          />
        )}
        {activeTab === 'hr' && <HR employees={employees} onAdd={(e) => setEmployees(prev => [...prev, { ...e, id: `e_${Date.now()}` }])} />}
        {activeTab === 'reports' && <Reports lines={lines} headers={headers} accounts={accounts} summary={summary} companySettings={companySettings} invoices={invoices} />}
        {activeTab === 'cashboxes' && <Cashboxes accounts={accounts} headers={headers} lines={lines} summary={summary} onQuickAdd={handleQuickAdd} />}
        {activeTab === 'inventory_report' && <InventoryReport inventory={inventory} invoices={invoices} />}
        {activeTab === 'transactions' && <TransactionList headers={headers} lines={lines} accounts={accounts} onDelete={(id) => { setHeaders(prev => prev.filter(h => h.id !== id)); setLines(prev => prev.filter(l => l.headerId !== id)); }} onQuickAdd={handleQuickAdd} />}
        {activeTab === 'add' && <TransactionForm onAdd={addTransaction} initialType={preselectedType} headers={headers} lines={lines} accounts={accounts} />}
        {activeTab === 'settings' && <Settings settings={companySettings} onSave={setCompanySettings} />}
        {activeTab === 'backup' && (
          <BackupRestore
            headers={headers}
            lines={lines}
            inventory={inventory}
            employees={employees}
            parties={parties}
            invoices={invoices}
            companySettings={companySettings}
            onRestore={(data) => {
              setHeaders(data.headers);
              setLines(data.lines);
              setInventory(data.inventory);
              setEmployees(data.employees);
              setParties(data.parties);
              setInvoices(data.invoices);
              setCompanySettings({ ...DEFAULT_SETTINGS, ...data.companySettings });
            }}
          />
        )}

        <div className="fixed bottom-28 left-6 z-[60] flex flex-col items-center gap-3 print:hidden">
          {isFabOpen && (
            <>
              <button onClick={() => handleQuickAdd(TransactionType.INCOME)} className="bg-emerald-500 text-white w-14 h-14 rounded-full shadow-xl flex items-center justify-center animate-in slide-in-from-bottom-4 duration-200">
                <ArrowUpIcon className="w-6 h-6 stroke-[3]" />
              </button>
              <button onClick={() => handleQuickAdd(TransactionType.EXPENSE)} className="bg-rose-500 text-white w-14 h-14 rounded-full shadow-xl flex items-center justify-center animate-in slide-in-from-bottom-8 duration-200">
                <ArrowDownIcon className="w-6 h-6 stroke-[3]" />
              </button>
            </>
          )}
          <button onClick={() => setIsFabOpen(!isFabOpen)} className={`${isFabOpen ? 'bg-slate-800 rotate-45' : 'bg-blue-600 shadow-blue-200'} text-white w-16 h-16 rounded-full shadow-2xl flex items-center justify-center transition-all duration-300 active:scale-90`}>
            <PlusIcon className="w-8 h-8 stroke-[2.5]" />
          </button>
        </div>
      </main>

      <nav className="fixed bottom-0 left-0 right-0 bg-white/95 backdrop-blur-2xl border-t border-slate-100 flex justify-around items-center h-24 px-4 shadow-lg z-50 rounded-t-[3rem] no-scrollbar overflow-x-auto whitespace-nowrap print:hidden">
        <button onClick={() => setActiveTab('dashboard')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'dashboard' ? 'text-blue-600' : 'text-slate-300'}`}>
          <HomeIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">الرئيسية</span>
        </button>
        <button onClick={() => setActiveTab('cashboxes')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'cashboxes' ? 'text-blue-600' : 'text-slate-300'}`}>
          <VaultIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">الصناديق</span>
        </button>
        <button onClick={() => setActiveTab('cashier')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'cashier' ? 'text-blue-600' : 'text-slate-300'}`}>
          <ShoppingBagIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">الفواتير</span>
        </button>
        <button onClick={() => setActiveTab('warehouse')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'warehouse' ? 'text-blue-600' : 'text-slate-300'}`}>
          <CubeIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">المخزن</span>
        </button>
        <button onClick={() => setActiveTab('inventory_report')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'inventory_report' ? 'text-blue-600' : 'text-slate-300'}`}>
          <BeakerIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">ذكاء المخزن</span>
        </button>
        <button onClick={() => setActiveTab('transactions')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'transactions' ? 'text-blue-600' : 'text-slate-300'}`}>
          <ListBulletIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">القيود</span>
        </button>
        <button onClick={() => setActiveTab('parties')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'parties' ? 'text-blue-600' : 'text-slate-300'}`}>
          <IdentificationIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">الأطراف</span>
        </button>
        <button onClick={() => setActiveTab('settings')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'settings' ? 'text-blue-600' : 'text-slate-300'}`}>
          <Cog6ToothIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">الإعدادات</span>
        </button>
        <button onClick={() => setActiveTab('backup')} className={`flex-shrink-0 px-4 flex flex-col items-center gap-1.5 transition-all ${activeTab === 'backup' ? 'text-blue-600' : 'text-slate-300'}`}>
          <ArrowDownTrayIcon className="w-5 h-5 stroke-[2.5]" />
          <span className="text-[8px] font-black uppercase tracking-wider">النسخ</span>
        </button>
      </nav>
    </div>
  );
};

export default App;
