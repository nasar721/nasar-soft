import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'database/app_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'ar';
  runApp(const NasserSoftApp());
}

class NasserSoftApp extends StatelessWidget {
  const NasserSoftApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ناصر سوفت',
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1457a6)),useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff5f7fb),inputDecorationTheme:const InputDecorationTheme(border:OutlineInputBorder(),filled:true,fillColor:Colors.white)),
    home: const HomePage(),
  );
}

String money(Object? value) => NumberFormat('#,##0.##').format((value as num?)?.toDouble() ?? 0);
String newId() => DateTime.now().microsecondsSinceEpoch.toString();

class HomePage extends StatefulWidget { const HomePage({super.key}); @override State<HomePage> createState()=>_HomePageState(); }
class _HomePageState extends State<HomePage> {
  int tab=0;
  final db=AppDatabase.instance;
  Map<String,dynamic> stats={};
  List<Map<String,Object?>> products=[],parties=[],invoices=[],cashboxes=[],learningRules=[],accounts=[],integrityIssues=[],voucherRows=[],profitAnalysis=[],warehouses=[];
  String selectedWarehouseId='warehouse_main';
  Map<String,dynamic> advanced={};
  Map<String,List<Map<String,Object?>>> cashboxHistory={};
  bool loading=true;
  @override void initState(){super.initState();refresh();}
  Future<void> refresh() async {
    final s=await db.dashboard(), p=await db.rows('products',orderBy:'name'), a=await db.rows('parties',orderBy:'name'), i=await db.rows('invoices',orderBy:'date DESC'), boxes=await db.cashboxBalances(), rules=await db.learningRules(), ac=await db.accountsForCashbox(), report=await db.advancedReport(), margins=await db.profitMarginAnalysis(), issues=await db.journalIntegrityIssues(), v=await db.vouchers(), wh=await db.rows('warehouses',orderBy:'name');
    final history=<String,List<Map<String,Object?>>>{};
    for (final box in boxes) {
      final boxId=box['id'].toString();
      history[boxId]=await db.cashboxTransactions(boxId, limit: 15);
    }
    if(!mounted)return; setState(() { stats=s; products=p; parties=a; invoices=i; cashboxes=boxes; learningRules=rules; accounts=ac; advanced=report; profitAnalysis=margins; integrityIssues=issues; cashboxHistory=history; voucherRows=v; warehouses=wh; if(!wh.any((w)=>w['id'].toString()==selectedWarehouseId && w['is_active']==1)){selectedWarehouseId=wh.firstWhere((w)=>w['is_active']==1,orElse:()=>{'id':'warehouse_main'})['id'].toString();} loading=false; });
  }
  @override
  Widget build(BuildContext context) {
    final pages = [dashboard(), invoicePage(), productPage(), partyPage(), reportPage(), cashboxPage(), learningPage(), voucherPage(), warehousePage()];
    return Scaffold(
      appBar: AppBar(
        title: const Text('ناصر سوفت', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        actions: [IconButton(tooltip: 'تحديث', onPressed: refresh, icon: const Icon(Icons.refresh))],
      ),
      body: loading ? const Center(child: CircularProgressIndicator()) : IndexedStack(index: tab, children: pages),
      floatingActionButton: tab == 1
          ? FloatingActionButton.extended(onPressed: newInvoice, icon: const Icon(Icons.add), label: const Text('فاتورة جديدة'))
          : tab == 2
              ? FloatingActionButton.extended(onPressed: editProduct, icon: const Icon(Icons.add), label: const Text('صنف جديد'))
              : tab == 3
                  ? FloatingActionButton.extended(onPressed: editParty, icon: const Icon(Icons.add), label: const Text('طرف جديد'))
                  : tab == 5
                      ? FloatingActionButton.extended(onPressed: createCashbox, icon: const Icon(Icons.add), label: const Text('صندوق جديد'))
                      : tab == 8
                          ? FloatingActionButton.extended(onPressed: createWarehouse, icon: const Icon(Icons.add), label: const Text('مستودع جديد'))
                          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (v) => setState(() => tab = v),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'الرئيسية'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'الفواتير'),
          NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'المخزون'),
          NavigationDestination(icon: Icon(Icons.people_outline), label: 'الأطراف'),
          NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'التقارير'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), label: 'الصناديق'),
          NavigationDestination(icon: Icon(Icons.psychology_outlined), label: 'التعلّم'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), label: 'السندات'),
          NavigationDestination(icon: Icon(Icons.warehouse_outlined), label: 'المستودعات'),
        ],
      ),
    );
  }
  Widget dashboard()=>RefreshIndicator(onRefresh:refresh,child:ListView(padding:const EdgeInsets.all(16),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:const Color(0xff1457a6),borderRadius:BorderRadius.circular(20)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('إدارة أعمالك في مكان واحد',style:TextStyle(color:Colors.white,fontSize:20,fontWeight:FontWeight.bold)),SizedBox(height:6),Text('يعمل محلياً دون الحاجة إلى الإنترنت',style:TextStyle(color:Colors.white70))])),
    const SizedBox(height:16),Wrap(spacing:10,runSpacing:10,children:[
      metric('إجمالي المبيعات',stats['income'],'payments',Colors.green),metric('المصروفات والتكلفة',stats['expenses'],'trending_down',Colors.deepOrange),
      metric('صافي الربح',stats['profit'],'account_balance_wallet',Colors.blue),metric('قيمة المخزون',stats['stock'],'inventory_2',Colors.purple),
      metric('ذمم العملاء',stats['receivable'],'person',Colors.teal),metric('ذمم الموردين',stats['payable'],'store',Colors.brown),
    ]),
    const SizedBox(height:18),Text('آخر الفواتير • ${stats['invoices']??0}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
    ...invoices.take(5).map((i)=>Card(child:ListTile(leading:CircleAvatar(child:Icon(i['type']=='SALE'?Icons.south_west:Icons.north_east)),title:Text('${i['number']} • ${i['party_name']}'),subtitle:Text(i['date'].toString().substring(0,10)),trailing:Text(money(i['total']))))),
    const SizedBox(height:20),OutlinedButton.icon(onPressed:backup,icon:const Icon(Icons.backup),label:const Text('نسخ احتياطي واستعادة')),
  ]));
  Widget metric(String title,Object? value,String icon,Color color)=>SizedBox(width:(MediaQuery.of(context).size.width-42)/2,child:Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon=='payments'?Icons.payments:icon=='trending_down'?Icons.trending_down:icon=='account_balance_wallet'?Icons.account_balance_wallet:icon=='inventory_2'?Icons.inventory_2:icon=='person'?Icons.person:Icons.store,color:color),const SizedBox(height:8),Text(title,style:const TextStyle(color:Colors.black54,fontSize:12)),const SizedBox(height:4),Text(money(value),style:const TextStyle(fontWeight:FontWeight.bold,fontSize:18))]))));
  Future<void> shareInvoice(Map<String, Object?> invoice) async {
    try {
      final details = await db.invoiceDetails(invoice['id'].toString());
      final header = details['invoice'] as Map<String, Object?>;
      final items = details['items'] as List<Map<String, Object?>>;
      final lines = <String>[
        'ناصر سوفت',
        header['type'] == 'SALE' ? 'فاتورة مبيعات' : 'فاتورة مشتريات',
        'رقم الفاتورة: ${header['number']}',
        'التاريخ: ${header['date']}',
        'الطرف: ${header['party_name']}',
        '--------------------------------',
        'الأصناف:',
        ...items.map((item) => '${item['name']} | ${money(item['quantity'])} × ${money(item['price'])} | خصم ${money(item['discount'])} | الإجمالي ${money(item['total'])}'),
        '--------------------------------',
        'الإجمالي قبل الضريبة: ${money(header['subtotal'])}',
        'الخصم: ${money(header['total_discount'])}',
        'الضريبة: ${money(header['tax'])}',
        'الإجمالي النهائي: ${money(header['total'])} YER',
        'المدفوع: ${money(header['paid_amount'])} YER',
        'المتبقي: ${money(header['balance_amount'])} YER',
        if ((header['notes']?.toString() ?? '').trim().isNotEmpty) 'ملاحظات: ${header['notes']}',
        '--------------------------------',
        'تم إنشاء المستند بواسطة ناصر سوفت',
      ];
      await Share.share(lines.join('\n'), subject: 'فاتورة ${header['number']}');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تجهيز الفاتورة: $e')));
    }
  }

  Future<void> shareVoucher(Map<String, Object?> voucher) async {
    try {
    final receipt = voucher['type'] == 'RECEIPT';
    final lines = [
      'ناصر سوفت',
      receipt ? 'سند قبض' : 'سند صرف',
      'رقم السند: ${voucher['number']}',
      'التاريخ: ${voucher['date']}',
      'الطرف: ${voucher['party_name']}',
      'الصندوق: ${voucher['cashbox_name'] ?? ''}',
      'المبلغ: ${money(voucher['amount'])} ${voucher['currency_code']}',
      'طريقة الدفع: ${voucher['payment_method']}',
      if ((voucher['reference']?.toString() ?? '').trim().isNotEmpty) 'المرجع: ${voucher['reference']}',
      if ((voucher['notes']?.toString() ?? '').trim().isNotEmpty) 'ملاحظات: ${voucher['notes']}',
      '--------------------------------',
      'تم إنشاء المستند بواسطة ناصر سوفت',
    ];
    await Share.share(lines.join('\n'), subject: '${receipt ? 'سند قبض' : 'سند صرف'} ${voucher['number']}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر مشاركة السند: $e')),
        );
      }
    }
  }

  Widget invoicePage() => ListView(
    padding: const EdgeInsets.all(12),
    children: invoices.isEmpty
        ? [const Center(child: Padding(padding: EdgeInsets.all(40), child: Text('لا توجد فواتير بعد')))]
        : invoices.map((i) => Card(
            child: ListTile(
              leading: Icon(i['type'] == 'SALE' ? Icons.point_of_sale : Icons.shopping_cart, color: i['type'] == 'SALE' ? Colors.green : Colors.orange),
              title: Text('${i['number']} • ${i['party_name']}'),
              subtitle: Text('${i['type'] == 'SALE' ? 'مبيعات' : 'مشتريات'} | متبقي: ${money(i['balance_amount'])}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(money(i['total']), style: const TextStyle(fontWeight: FontWeight.bold)),
                IconButton(tooltip: 'مشاركة / طباعة', onPressed: () => shareInvoice(i), icon: const Icon(Icons.print_outlined)),
              ]),
            ),
          )).toList(),
  );

  Widget voucherPage() => RefreshIndicator(
    onRefresh: refresh,
    child: ListView(padding: const EdgeInsets.all(12), children: [
      const Text('سندات القبض والصرف', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('كل سند يُسجل بقيد محاسبي مزدوج ويرتبط بحركة الصندوق، ويمكن ربطه بفاتورة لتحديث المتبقي تلقائيًا.', style: TextStyle(color: Colors.black54))),
      Align(alignment: AlignmentDirectional.centerStart, child: OutlinedButton.icon(onPressed: createJournalEntry, icon: const Icon(Icons.menu_book), label: const Text('قيد يومية جديد'))),
      if (voucherRows.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('لا توجد سندات مسجلة بعد.'))),
      for (final v in voucherRows)
        Card(child: ListTile(
          leading: CircleAvatar(backgroundColor: v['type'] == 'RECEIPT' ? Colors.teal.shade50 : Colors.orange.shade50,
            child: Icon(v['type'] == 'RECEIPT' ? Icons.call_received : Icons.call_made,
              color: v['type'] == 'RECEIPT' ? Colors.teal : Colors.deepOrange)),
          title: Text('${v['number']} • ${v['party_name']}'),
          subtitle: Text('${v['type'] == 'RECEIPT' ? 'سند قبض' : 'سند صرف'} • ${v['cashbox_name'] ?? ''} • ${v['date']}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(money(v['amount']), style: const TextStyle(fontWeight: FontWeight.bold)),
            IconButton(tooltip: 'مشاركة / طباعة', onPressed: () => shareVoucher(v), icon: const Icon(Icons.print_outlined)),
          ]),
        )),
    ]),
  );

  Widget productPage() => ListView(
    padding: const EdgeInsets.all(12),
    children: products.isEmpty
        ? [const Center(child: Padding(padding: EdgeInsets.all(40), child: Text('لا توجد أصناف. أضف أول صنف.')))]
        : products.map((p) => Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.inventory_2)),
              title: Text('${p['name']}'),
              subtitle: Text('كود: ${p['sku']} • تكلفة: ${money(p['cost'])}'),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Text('الكمية'),
                Text(money(p['quantity']), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
            ),
          )).toList(),
  );

  Widget partyPage() => ListView(
    padding: const EdgeInsets.all(12),
    children: parties.isEmpty
        ? [const Center(child: Padding(padding: EdgeInsets.all(40), child: Text('لا يوجد عملاء أو موردون بعد')))]
        : parties.map((p) => Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text('${p['name']}'),
              subtitle: Text('${p['type'] == 'CUSTOMER' ? 'عميل' : 'مورد'} • ${p['phone']}'),
              trailing: Text(money(p['initial_balance'])),
            ),
          )).toList(),
  );

  Widget profitMarginSection() {
    if (profitAnalysis.isEmpty) {
      return const Card(child: Padding(
        padding: EdgeInsets.all(16),
        child: Text('سيظهر تحليل هوامش الربح بعد تسجيل فواتير مبيعات وإدخال تكلفة الأصناف.'),
      ));
    }
    final highestAbsoluteProfit = profitAnalysis.fold<double>(0, (value, item) {
      final profit = (item['gross_profit'] as num?)?.toDouble() ?? 0;
      return profit.abs() > value ? profit.abs() : value;
    });
    final topMargin = profitAnalysis.reduce((a, b) =>
      ((a['margin_percent'] as num?)?.toDouble() ?? -999) >
      ((b['margin_percent'] as num?)?.toDouble() ?? -999) ? a : b);
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.auto_awesome, color: Colors.indigo),
          SizedBox(width: 8),
          Expanded(child: Text('تحليل هامش الربح الذكي', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 4),
        const Text('ترتيب الأصناف حسب الربح الإجمالي، باستخدام تكلفة البيع المحفوظة متى توفرت.', style: TextStyle(color: Colors.black54, fontSize: 12)),
        const SizedBox(height: 12),
        for (var index = 0; index < profitAnalysis.length; index++)
          Builder(builder: (context) {
            final item = profitAnalysis[index];
            final profit = (item['gross_profit'] as num?)?.toDouble() ?? 0;
            final margin = (item['margin_percent'] as num?)?.toDouble() ?? 0;
            final ratio = highestAbsoluteProfit > 0
                ? (profit.abs() / highestAbsoluteProfit).clamp(0.0, 1.0).toDouble()
                : 0.0;
            final color = profit < 0
                ? Colors.red
                : margin < 10
                    ? Colors.deepOrange
                    : margin < 25
                        ? Colors.amber.shade800
                        : Colors.teal;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${index + 1}. ${item['name']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                  Text('${margin.toStringAsFixed(1)}%', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 5),
                ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(
                  value: ratio, minHeight: 9, color: color, backgroundColor: Colors.black12,
                )),
                const SizedBox(height: 3),
                Text('ربح: ${money(profit)} • مبيعات: ${money(item['net_sales'])}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                Text(item['is_historical_cost'] == true ? 'التكلفة: محفوظة وقت البيع' : 'التكلفة: تقديرية للسجلات القديمة', style: TextStyle(fontSize: 10, color: item['is_historical_cost'] == true ? Colors.teal : Colors.deepOrange)),
              ]),
            );
          }),
        const Divider(),
        Text('أفضل هامش حالياً: ${topMargin['name']} • ${((topMargin['margin_percent'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)}%',
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
        const SizedBox(height: 8),
        for (final item in profitAnalysis.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero, dense: true,
            title: Text(item['name'].toString()),
            subtitle: Text(item['recommendation'].toString()),
            trailing: item['suggested_price'] == null
                ? const Text('أدخل التكلفة', style: TextStyle(fontSize: 11))
                : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    const Text('سعر مستهدف 30%'),
                    Text(money(item['suggested_price']), style: const TextStyle(fontWeight: FontWeight.bold)),
                  ]),
          ),
        const SizedBox(height: 4),
        const Text('التحليل محلي ويعمل دون إنترنت. السعر المستهدف يفترض هامشاً إجمالياً قدره 30% قبل المصاريف والضرائب، وليس تغييراً تلقائياً للسعر. الفواتير الجديدة تحفظ تكلفة الصنف وقت البيع؛ أما الفواتير القديمة فتستخدم التكلفة الحالية كتقدير.',
          style: TextStyle(fontSize: 11, color: Colors.black54)),
      ]),
    ));
  }

  Widget reportPage() {
    final monthly = (advanced['monthly'] as List?) ?? const [];
    final buckets = <Map<String, Object>>[
      {'label': 'حتى 30 يومًا', 'receivable': 0.0, 'payable': 0.0, 'count': 0},
      {'label': '31–60 يومًا', 'receivable': 0.0, 'payable': 0.0, 'count': 0},
      {'label': '61–90 يومًا', 'receivable': 0.0, 'payable': 0.0, 'count': 0},
      {'label': 'أكثر من 90 يومًا', 'receivable': 0.0, 'payable': 0.0, 'count': 0},
    ];
    double receivable = 0, payable = 0, lateReceivable = 0, latePayable = 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final invoice in invoices) {
      final balance = (invoice['balance_amount'] as num?)?.toDouble() ?? 0;
      if (balance <= 0.01) continue;
      final date = DateTime.tryParse(invoice['date']?.toString() ?? '');
      if (date == null) continue;
      final age = today.difference(DateTime(date.year, date.month, date.day)).inDays;
      final index = age <= 30 ? 0 : age <= 60 ? 1 : age <= 90 ? 2 : 3;
      final sale = invoice['type'] == 'SALE';
      final key = sale ? 'receivable' : 'payable';
      buckets[index][key] = (buckets[index][key] as double) + balance;
      buckets[index]['count'] = (buckets[index]['count'] as int) + 1;
      if (sale) { receivable += balance; if (age > 30) lateReceivable += balance; }
      else { payable += balance; if (age > 30) latePayable += balance; }
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text('ملخص الحسابات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Card(color: integrityIssues.isEmpty ? Colors.green.shade50 : Colors.orange.shade50,
        child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(integrityIssues.isEmpty ? Icons.verified_outlined : Icons.warning_amber_rounded,
              color: integrityIssues.isEmpty ? Colors.green.shade800 : Colors.deepOrange),
            const SizedBox(width: 8),
            Expanded(child: Text(integrityIssues.isEmpty ? 'فحص القيود: لا توجد فروقات ظاهرة' : 'تنبيه: توجد ${integrityIssues.length} قيود تحتاج مراجعة',
              style: const TextStyle(fontWeight: FontWeight.bold))),
          ]),
          for (final issue in integrityIssues.take(5))
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('${issue['date']} • ${issue['description']} • ${issue['currency_code']} • مدين: ${money(issue['debit_total'])} / دائن: ${money(issue['credit_total'])}')),
          if (integrityIssues.length > 5) Text('وهناك ${integrityIssues.length - 5} قيود أخرى.'),
        ]))),
      const SizedBox(height: 12),
      for (final entry in <String, Object?>{
        'إجمالي المبيعات': stats['income'], 'التكاليف والمصروفات': stats['expenses'],
        'صافي الربح التقديري': stats['profit'], 'قيمة المخزون بالتكلفة': stats['stock'],
        'مستحقات العملاء': stats['receivable'], 'مستحقات الموردين': stats['payable'], 'عدد الفواتير': stats['invoices'],
      }.entries)
        Card(child: ListTile(title: Text(entry.key), trailing: Text(entry.value is num ? money(entry.value) : '${entry.value ?? 0}', style: const TextStyle(fontWeight: FontWeight.bold)))), 
      const SizedBox(height: 16),
      profitMarginSection(),
      const SizedBox(height: 16),
      const Text('تقييم المخزون حسب المستودع', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const Padding(
        padding: EdgeInsets.only(top: 4, bottom: 8),
        child: Text('القيمة تقديرية وفق تكلفة الصنف الحالية، ولا تمثل تكلفة تاريخية لكل دفعة.', style: TextStyle(color: Colors.black54, fontSize: 12)),
      ),
      FutureBuilder<List<Map<String, Object?>>>(
        future: db.warehouseStockSummary(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Card(child: Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())));
          }
          if (snapshot.hasError) {
            return Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('تعذر تحميل تقييم المخزون: ${snapshot.error}')));
          }
          final summaries = snapshot.data ?? const <Map<String, Object?>>[];
          if (summaries.isEmpty) return const Card(child: ListTile(title: Text('لا توجد مستودعات نشطة.')));
          return Column(children: summaries.map((summary) => Card(
            child: ListTile(
              leading: const Icon(Icons.warehouse_outlined),
              title: Text('${summary['warehouse_name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('أصناف لها رصيد: ${summary['item_count']} • إجمالي الوحدات: ${summary['total_quantity']}'),
              trailing: Text(money(summary['stock_value']), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          )).toList());
        },
      ),
      const SizedBox(height: 16),
      const Text('أعمار الديون', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const Padding(padding: EdgeInsets.only(top: 4, bottom: 8),
        child: Text('التصنيف محسوب من تاريخ الفاتورة؛ لا يوجد تاريخ استحقاق مستقل محفوظ حاليًا.', style: TextStyle(color: Colors.black54, fontSize: 12))),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ذمم العملاء: ${money(receivable)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
        Text('المتأخر أكثر من 30 يومًا: ${money(lateReceivable)}'),
        const Divider(),
        Text('ذمم الموردين: ${money(payable)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
        Text('المتأخر أكثر من 30 يومًا: ${money(latePayable)}'),
      ]))),
      for (final bucket in buckets)
        Card(child: ListTile(title: Text('${bucket['label']}'), subtitle: Text('عدد الفواتير: ${bucket['count']}'),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('عملاء: ${money(bucket['receivable'])}', style: const TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
            Text('موردون: ${money(bucket['payable'])}', style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold)),
          ]))),
      const SizedBox(height: 16),
      const Text('حركات الصناديق حسب العملة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      for (final movement in (advanced['cash_movements'] as List? ?? const []))
        Card(child: ListTile(title: Text('${movement['currency_code']}'),
          subtitle: Text('إيداعات: ${money(movement['cash_in'])}'),
          trailing: Text('صرف: ${money(movement['cash_out'])}', style: const TextStyle(fontWeight: FontWeight.bold)))), 
      const SizedBox(height: 16),
      const Text('ملخص شهري — آخر 12 شهرًا', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      if (monthly.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('لا توجد بيانات شهرية كافية بعد.')),
      for (final row in monthly)
        Card(child: ListTile(title: Text('${row['month']}'),
          subtitle: Text('فواتير: ${row['invoice_count']} • مشتريات: ${money(row['purchases'])}'),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            const Text('المبيعات'), Text(money(row['sales']), style: const TextStyle(fontWeight: FontWeight.bold)),
          ]))),
      const SizedBox(height: 8),
      const Text('صافي الربح مؤشر مبسط من القيود المسجلة، وليس قائمة دخل نهائية. راجع التسويات والضرائب والجرد قبل الاعتماد المحاسبي.', style: TextStyle(color: Colors.black54)),
    ]);
  }

  Widget cashboxPage() => RefreshIndicator(
    onRefresh: refresh,
    child: ListView(padding: const EdgeInsets.all(12), children: [
      const Text('الصناديق المالية', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const Text('كل صندوق مرتبط بحساب مستقل وقيوده محفوظة في دفتر اليومية.'),
      const SizedBox(height: 10),
      if (cashboxes.length > 1)
        Align(alignment: AlignmentDirectional.centerStart, child: OutlinedButton.icon(
          onPressed: transferCashboxes,
          icon: const Icon(Icons.swap_horiz),
          label: const Text('تحويل بين الصناديق'),
        )),
      if (cashboxes.isEmpty) const Text('لا توجد صناديق. أنشئ الصندوق الأول.'),
      for (final box in cashboxes)
        Card(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), child: Row(children: [
            const Icon(Icons.account_balance_wallet, color: Color(0xff1457a6)),
            const SizedBox(width: 8),
            Expanded(child: Text('${box['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17))),
            Text('${box['currency_code']}'),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('الرصيد: ${money(box['balance'])}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 8, children: [
            OutlinedButton.icon(onPressed: () => cashboxMovement(box, 'IN'), icon: const Icon(Icons.call_received), label: const Text('إيداع')),
            OutlinedButton.icon(onPressed: () => cashboxMovement(box, 'OUT'), icon: const Icon(Icons.call_made), label: const Text('صرف')),
          ])),
          ExpansionTile(
            title: const Text('سجل الحركات'),
            subtitle: Text('${(cashboxHistory[box['id'].toString()] ?? const []).length} حركة حديثة'),
            children: [
              if ((cashboxHistory[box['id'].toString()] ?? const []).isEmpty)
                const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد حركات مسجلة لهذا الصندوق.')),
              for (final movement in (cashboxHistory[box['id'].toString()] ?? const []))
                ListTile(
                  dense: true,
                  leading: Icon(movement['direction'] == 'IN' ? Icons.south_west : Icons.north_east,
                    color: movement['direction'] == 'IN' ? Colors.green : Colors.deepOrange),
                  title: Text('${movement['description'].toString().isEmpty ? 'حركة صندوق' : movement['description']}'),
                  subtitle: Text('${movement['date']} • ${movement['account_name'] ?? 'حساب مقابل'}'),
                  trailing: Text('${movement['direction'] == 'IN' ? '+' : '-'}${money(movement['amount'])}'),
                ),
            ],
          ),
        ])),
    ]),
  );

  Widget learningPage() => RefreshIndicator(
    onRefresh: refresh,
    child: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('التعلّم الذاتي الموجّه', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      const Text('يتعلم التطبيق من التصنيفات التي تؤكدها بنفسك. يقترح الحساب المناسب عند تكرار الوصف، ولا ينشئ قيودًا ولا يغيّر الأرصدة تلقائيًا.', style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 12),
      if (learningRules.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('لا توجد قواعد تعلّم بعد. عند تسجيل حركة صندوق، اختر «تذكّر هذا التصنيف» لبناء أول قاعدة.'))),
      for (final rule in learningRules)
        Card(child: ListTile(
          leading: const Icon(Icons.auto_awesome),
          title: Text('${rule['keyword']}'),
          subtitle: Text('التصنيف: ${rule['account_name'] ?? rule['account_id']} • مرات الاستخدام: ${rule['use_count']}'),
        )),
    ]),
  );

  Future<void> createJournalEntry() async {
    final journalAccounts = await db.rows('accounts', orderBy: 'name');
    final currencies = await db.rows('currencies', orderBy: 'code');
    if (journalAccounts.length < 2 || currencies.isEmpty || !mounted) return;
    String debit = journalAccounts.first['id'].toString();
    String credit = journalAccounts.firstWhere((a) => a['id'].toString() != debit)['id'].toString();
    String currency = currencies.first['code'].toString();
    final description = TextEditingController(), amount = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: const Text('قيد يومية يدوي'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        field(description, 'بيان العملية'),
        DropdownButtonFormField<String>(initialValue: debit, isExpanded: true, decoration: const InputDecoration(labelText: 'الحساب المدين'),
          items: journalAccounts.map((a) => DropdownMenuItem(value: a['id'].toString(), child: Text(a['name'].toString()))).toList(),
          onChanged: (v) => set(() { debit = v ?? debit; if (debit == credit) credit = journalAccounts.firstWhere((a) => a['id'].toString() != debit)['id'].toString(); })),
        DropdownButtonFormField<String>(initialValue: credit, isExpanded: true, decoration: const InputDecoration(labelText: 'الحساب الدائن'),
          items: journalAccounts.where((a) => a['id'].toString() != debit).map((a) => DropdownMenuItem(value: a['id'].toString(), child: Text(a['name'].toString()))).toList(),
          onChanged: (v) => set(() => credit = v ?? credit)),
        field(amount, 'المبلغ', number: true),
        DropdownButtonFormField<String>(initialValue: currency, decoration: const InputDecoration(labelText: 'العملة'),
          items: currencies.map((x) => DropdownMenuItem(value: x['code'].toString(), child: Text('${x['name']} (${x['code']})'))).toList(),
          onChanged: (v) => set(() => currency = v ?? currency)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ القيد'))],
    )));
    if (ok == true) {
      try {
        await db.recordJournalEntry(description: description.text, debitAccountId: debit,
          creditAccountId: credit, amount: double.tryParse(amount.text) ?? 0, currencyCode: currency);
        await refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ قيد اليومية المتوازن.')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> createVoucher() async {
    if (cashboxes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أنشئ صندوقًا أولاً لتسجيل السند.')));
      return;
    }
    String type = 'RECEIPT', boxId = cashboxes.first['id'].toString();
    String partyId = '', invoiceId = '', method = 'cash';
    final amount = TextEditingController(), reference = TextEditingController(), notes = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) {
      final eligibleParties = parties.where((p) => p['type'] == (type == 'RECEIPT' ? 'CUSTOMER' : 'SUPPLIER')).toList();
      final eligibleInvoices = invoices.where((i) => i['type'] == (type == 'RECEIPT' ? 'SALE' : 'SUPPLY') &&
        (i['balance_amount'] as num).toDouble() > 0.01 &&
        (partyId.isEmpty || i['party_id'] == partyId)).toList();
      if (partyId.isNotEmpty && !eligibleParties.any((p) => p['id'].toString() == partyId)) partyId = '';
      if (invoiceId.isNotEmpty && !eligibleInvoices.any((i) => i['id'].toString() == invoiceId)) invoiceId = '';
      return AlertDialog(
        title: Text(type == 'RECEIPT' ? 'إنشاء سند قبض' : 'إنشاء سند صرف'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'نوع السند'),
            items: const [DropdownMenuItem(value: 'RECEIPT', child: Text('قبض من عميل')), DropdownMenuItem(value: 'PAYMENT', child: Text('صرف لمورد'))],
            onChanged: (v) => set(() { type = v ?? 'RECEIPT'; partyId = ''; invoiceId = ''; })),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(initialValue: boxId, isExpanded: true, decoration: const InputDecoration(labelText: 'الصندوق'),
            items: cashboxes.map((b) => DropdownMenuItem(value: b['id'].toString(), child: Text('${b['name']} • ${b['currency_code']}'))).toList(),
            onChanged: (v) => set(() => boxId = v ?? boxId)),
          DropdownButtonFormField<String>(initialValue: partyId.isEmpty ? null : partyId, isExpanded: true, decoration: const InputDecoration(labelText: 'العميل / المورد (اختياري عند ربط فاتورة)'),
            items: eligibleParties.map((p) => DropdownMenuItem(value: p['id'].toString(), child: Text(p['name'].toString()))).toList(),
            onChanged: (v) => set(() { partyId = v ?? ''; invoiceId = ''; })),
          DropdownButtonFormField<String>(initialValue: invoiceId.isEmpty ? null : invoiceId, isExpanded: true, decoration: const InputDecoration(labelText: 'الفاتورة المرتبطة (اختياري)'),
            items: eligibleInvoices.map((i) => DropdownMenuItem(value: i['id'].toString(), child: Text('${i['number']} • متبقي ${money(i['balance_amount'])}'))).toList(),
            onChanged: (v) => set(() => invoiceId = v ?? '')),
          field(amount, 'المبلغ', number: true),
          DropdownButtonFormField<String>(initialValue: method, decoration: const InputDecoration(labelText: 'طريقة الدفع'),
            items: const [DropdownMenuItem(value: 'cash', child: Text('نقدًا')), DropdownMenuItem(value: 'bank', child: Text('تحويل بنكي')), DropdownMenuItem(value: 'other', child: Text('أخرى'))],
            onChanged: (v) => set(() => method = v ?? 'cash')),
          field(reference, 'رقم مرجع / حوالة'), field(notes, 'ملاحظات'),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ السند'))],
      );
    }));
    if (ok == true) {
      try {
        final linkedInvoice = invoiceId.isEmpty ? null : invoices.firstWhere((i) => i['id'].toString() == invoiceId);
        final selectedParty = partyId.isEmpty ? null : parties.firstWhere((p) => p['id'].toString() == partyId);
        await db.recordPartyVoucher(type: type,
          partyName: selectedParty?['name']?.toString() ?? linkedInvoice?['party_name']?.toString() ?? '',
          partyId: partyId.isEmpty ? null : partyId, invoiceId: invoiceId.isEmpty ? null : invoiceId,
          cashboxId: boxId, amount: double.tryParse(amount.text) ?? 0,
          paymentMethod: method, reference: reference.text, notes: notes.text);
        await refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ السند وتحديث القيد ورصيد الفاتورة إن كانت مرتبطة.')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> createCashbox() async {
    final name = TextEditingController(), opening = TextEditingController(text: '0');
    String currency = 'YER';
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: const Text('إنشاء صندوق جديد'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        field(name, 'اسم الصندوق'),
        DropdownButtonFormField<String>(initialValue: currency, decoration: const InputDecoration(labelText: 'العملة'), items: const [
          DropdownMenuItem(value: 'YER', child: Text('ريال يمني')),
          DropdownMenuItem(value: 'SAR', child: Text('ريال سعودي')),
          DropdownMenuItem(value: 'USD', child: Text('دولار أمريكي')),
        ], onChanged: (v) => set(() => currency = v ?? 'YER')),
        field(opening, 'الرصيد الافتتاحي', number: true),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حفظ'))],
    )));
    if (ok == true) {
      try { await db.createCashbox(name: name.text, currencyCode: currency, openingBalance: double.tryParse(opening.text) ?? 0); await refresh(); }
      catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    }
  }

  Future<void> cashboxMovement(Map<String,Object?> box, String direction) async {
    final amount = TextEditingController(), description = TextEditingController();
    final choices = accounts.where((a) => a['id'] != box['account_id']).toList();
    if (choices.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('لا توجد حسابات مقابلة متاحة.'))); return; }
    String selectedAccount = (choices.firstWhere((a) => a['id'] == 'acc_other_exp', orElse: () => choices.first)['id']).toString();
    bool remember = false;
    final ok = await showDialog<bool>(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: Text(direction == 'IN' ? 'إيداع في ${box['name']}' : 'صرف من ${box['name']}'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        field(amount, 'المبلغ', number: true),
        field(description, 'البيان / الوصف'),
        DropdownButtonFormField<String>(initialValue: selectedAccount, isExpanded: true, decoration: const InputDecoration(labelText: 'الحساب المقابل'), items: choices.map((a) => DropdownMenuItem(value: a['id'].toString(), child: Text(a['name'].toString(), overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => set(() => selectedAccount = v ?? selectedAccount)),
        TextButton.icon(onPressed: () async {
          final suggestion = await db.suggestAccountForDescription(description.text);
          if (suggestion != null && choices.any((a) => a['id'] == suggestion)) set(() => selectedAccount = suggestion);
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(suggestion == null ? 'لا يوجد تصنيف متعلم لهذا الوصف.' : 'تم اقتراح التصنيف المحفوظ؛ راجعه قبل الحفظ.')));
        }, icon: const Icon(Icons.lightbulb_outline), label: const Text('اقتراح تصنيف متعلم')),
        CheckboxListTile(value: remember, onChanged: (v) => set(() => remember = v ?? false), title: const Text('تذكّر هذا التصنيف للحركات المشابهة'), controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تسجيل الحركة'))],
    )));
    if (ok == true) {
      try {
        await db.recordCashboxMovement(cashboxId: box['id'].toString(), direction: direction, amount: double.tryParse(amount.text) ?? 0, description: description.text, contraAccountId: selectedAccount, rememberClassification: remember);
        await refresh();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تسجيل الحركة والقيد المتوازن.')));
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    }
  }

  Future<void> transferCashboxes() async {
    final eligible = <String, List<Map<String,Object?>>>{};
    for (final box in cashboxes) {
      final currency = box['currency_code'].toString();
      eligible.putIfAbsent(currency, () => []).add(box);
    }
    final currencies = eligible.keys.where((code) => eligible[code]!.length > 1).toList();
    if (currencies.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يلزم وجود صندوقين على الأقل بالعملة نفسها للتحويل المباشر.')),
      );
      return;
    }
    final amount = TextEditingController();
    final description = TextEditingController();
    String currency = currencies.first;
    String fromId = eligible[currency]!.first['id'].toString();
    String toId = eligible[currency]![1]['id'].toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final options = eligible[currency]!;
        if (!options.any((box) => box['id'].toString() == fromId)) {
          fromId = options.first['id'].toString();
        }
        if (!options.any((box) => box['id'].toString() == toId) || toId == fromId) {
          toId = options.firstWhere((box) => box['id'].toString() != fromId)['id'].toString();
        }
        return AlertDialog(
          title: const Text('تحويل بين الصناديق'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: currency,
              decoration: const InputDecoration(labelText: 'العملة'),
              items: currencies.map((code) => DropdownMenuItem(value: code, child: Text(code))).toList(),
              onChanged: (value) => set(() {
                currency = value ?? currency;
                fromId = eligible[currency]!.first['id'].toString();
                toId = eligible[currency]![1]['id'].toString();
              }),
            ),
            DropdownButtonFormField<String>(
              initialValue: fromId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'من الصندوق'),
              items: options.map((box) => DropdownMenuItem(
                value: box['id'].toString(),
                child: Text(box['name'].toString(), overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: (value) => set(() {
                fromId = value ?? fromId;
                if (toId == fromId) {
                  toId = options.firstWhere((box) => box['id'].toString() != fromId)['id'].toString();
                }
              }),
            ),
            DropdownButtonFormField<String>(
              initialValue: toId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'إلى الصندوق'),
              items: options.where((box) => box['id'].toString() != fromId).map((box) => DropdownMenuItem(
                value: box['id'].toString(),
                child: Text(box['name'].toString(), overflow: TextOverflow.ellipsis),
              )).toList(),
              onChanged: (value) => set(() => toId = value ?? toId),
            ),
            field(amount, 'المبلغ', number: true),
            field(description, 'البيان / الوصف'),
            const Text('سيُسجّل التحويل بقيد مزدوج وحركتين مترابطتين في سجل الصندوقين.'),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تنفيذ التحويل')),
          ],
        );
      }),
    );
    if (ok == true) {
      try {
        await db.transferCashboxFunds(
          fromCashboxId: fromId,
          toCashboxId: toId,
          amount: double.tryParse(amount.text) ?? 0,
          description: description.text,
        );
        await refresh();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم التحويل وتسجيل القيد في الصندوقين.')),
          );
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Widget warehousePage() => FutureBuilder<List<Map<String,Object?>>>(
    future: db.warehouseBalances(selectedWarehouseId),
    builder: (context, snapshot) {
      final balances = snapshot.data ?? <Map<String,Object?>>[];
      final active = warehouses.where((w)=>w['is_active']==1).toList();
      return ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('إدارة المستودعات', style: TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
          const SizedBox(height:10),
          DropdownButtonFormField<String>(
            initialValue: active.any((w)=>w['id'].toString()==selectedWarehouseId) ? selectedWarehouseId : null,
            decoration: const InputDecoration(labelText:'المستودع المحدد'),
            items: active.map((w)=>DropdownMenuItem(value:w['id'].toString(),child:Text(w['name'].toString()))).toList(),
            onChanged:(v)=>setState(()=>selectedWarehouseId=v??selectedWarehouseId),
          ),
          const SizedBox(height:8),
          Align(alignment:Alignment.centerLeft,child:OutlinedButton.icon(onPressed:transferWarehouse,icon:const Icon(Icons.swap_horiz),label:const Text('تحويل مخزون'))),
        ]))),
        if(snapshot.connectionState==ConnectionState.waiting) const Center(child:CircularProgressIndicator()),
        if(snapshot.hasError) Text('تعذر تحميل الأرصدة: ${snapshot.error}'),
        if(snapshot.hasData) ...[
          Text('أرصدة الأصناف (${balances.length})',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
          FutureBuilder<List<Map<String,Object?>>>(
            future: db.stockMovementReport(selectedWarehouseId,limit:100),
            builder:(context,movementsSnapshot){
              final movements=movementsSnapshot.data??<Map<String,Object?>>[];
              return Card(child:ExpansionTile(
                leading:const Icon(Icons.history),
                title:const Text('سجل حركة المخزون'),
                subtitle:Text('${movements.length} حركة حديثة'),
                children:[
                  if(movementsSnapshot.connectionState==ConnectionState.waiting) const Padding(padding:EdgeInsets.all(12),child:CircularProgressIndicator()),
                  if(movementsSnapshot.hasError) Padding(padding:const EdgeInsets.all(12),child:Text('تعذر تحميل الحركات: ${movementsSnapshot.error}')),
                  if(movements.isEmpty && !movementsSnapshot.hasError) const Padding(padding:EdgeInsets.all(12),child:Text('لا توجد حركات لهذا المستودع.')),
                  ...movements.map((movement){
                    final kind=movement['movement_type'].toString();
                    final incoming=['OPENING','PURCHASE','TRANSFER_IN','ADJUSTMENT'].contains(kind);
                    final label=switch(kind){
                      'OPENING'=>'رصيد افتتاحي','PURCHASE'=>'شراء','SALE'=>'بيع',
                      'TRANSFER_IN'=>'تحويل وارد','TRANSFER_OUT'=>'تحويل صادر',
                      'ADJUSTMENT'=>'تسوية مخزون',_=>kind,
                    };
                    return ListTile(
                      dense:true,
                      leading:Icon(incoming?Icons.south_west:Icons.north_east,color:incoming?Colors.green:Colors.deepOrange),
                      title:Text('${movement['product_name']} • $label'),
                      subtitle:Text('${movement['date']} • ${movement['notes']??''}'),
                      trailing:Text('${incoming?'+':'-'}${money(movement['quantity'])}',style:const TextStyle(fontWeight:FontWeight.bold)),
                    );
                  }),
                ],
              ));
            },
          ),
          ...balances.map((p)=>Card(child:ListTile(
            leading:const CircleAvatar(child:Icon(Icons.inventory_2_outlined)),
            title:Text(p['name'].toString()),
            subtitle:Text('SKU: ${p['sku']??'—'}'),
            trailing:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.end,children:[
              Text(money(p['quantity']),style:const TextStyle(fontWeight:FontWeight.bold)),
              Text('متاح',style:TextStyle(color:Colors.grey.shade600,fontSize:11)),
            ]),
          ))),
        ],
      ]);
    },
  );

  Future<void> createWarehouse() async {
    final name=TextEditingController(), location=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title:const Text('إضافة مستودع'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[field(name,'اسم المستودع'),field(location,'الموقع / الوصف')]),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))],
    ));
    if(ok==true){
      try{await db.createWarehouse(name:name.text,location:location.text);await refresh();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم إنشاء المستودع.')));}
      catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    }
  }

  Future<void> transferWarehouse() async {
    final active=warehouses.where((w)=>w['is_active']==1).toList();
    if(active.length<2 || products.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أضف مستودعاً آخر وصنفاً قبل التحويل.')));return;}
    String from=selectedWarehouseId, to=active.firstWhere((w)=>w['id'].toString()!=from)['id'].toString();
    String productId=products.first['id'].toString();
    final quantity=TextEditingController(text:'1'), notes=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(
      title:const Text('تحويل مخزون بين المستودعات'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(initialValue:from,decoration:const InputDecoration(labelText:'من مستودع'),items:active.map((w)=>DropdownMenuItem(value:w['id'].toString(),child:Text(w['name'].toString()))).toList(),onChanged:(v)=>set(()=>from=v??from)),
        DropdownButtonFormField<String>(initialValue:to,decoration:const InputDecoration(labelText:'إلى مستودع'),items:active.where((w)=>w['id'].toString()!=from).map((w)=>DropdownMenuItem(value:w['id'].toString(),child:Text(w['name'].toString()))).toList(),onChanged:(v)=>set(()=>to=v??to)),
        DropdownButtonFormField<String>(initialValue:productId,decoration:const InputDecoration(labelText:'الصنف'),items:products.map((p)=>DropdownMenuItem(value:p['id'].toString(),child:Text(p['name'].toString()))).toList(),onChanged:(v)=>set(()=>productId=v??productId)),
        field(quantity,'الكمية',number:true),field(notes,'ملاحظات'),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('تنفيذ التحويل'))],
    )));
    if(ok==true){
      try{await db.transferWarehouseStock(productId:productId,fromWarehouseId:from,toWarehouseId:to,quantity:double.tryParse(quantity.text)??0,notes:notes.text);await refresh();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم التحويل وتسجيل حركتي المخزون.')));}
      catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    }
  }

  Future<void> editProduct() async {
    final name=TextEditingController(),sku=TextEditingController(),category=TextEditingController(),price=TextEditingController(),cost=TextEditingController(),qty=TextEditingController();
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('إضافة صنف'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[field(name,'اسم الصنف'),field(sku,'الباركود / SKU'),field(category,'التصنيف'),field(price,'سعر البيع',number:true),field(cost,'التكلفة',number:true),field(qty,'الكمية الافتتاحية',number:true)])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))]));
    if(ok==true&&name.text.trim().isNotEmpty){await db.addProduct({'id':newId(),'name':name.text.trim(),'sku':sku.text,'category':category.text,'price':double.tryParse(price.text)??0,'cost':double.tryParse(cost.text)??0,'quantity':double.tryParse(qty.text)??0,'created_at':DateTime.now().toIso8601String()});await refresh();}
  }
  Future<void> editParty() async {
    final name=TextEditingController(),phone=TextEditingController(),address=TextEditingController(),balance=TextEditingController();
    String type='CUSTOMER';
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('إضافة عميل أو مورد'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[field(name,'الاسم'),DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'النوع'),items:const [DropdownMenuItem(value:'CUSTOMER',child:Text('عميل')),DropdownMenuItem(value:'SUPPLIER',child:Text('مورد'))],onChanged:(v)=>set(()=>type=v??'CUSTOMER')),field(phone,'الهاتف'),field(address,'العنوان'),field(balance,'الرصيد الافتتاحي',number:true)])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ'))])));
    if(ok==true&&name.text.trim().isNotEmpty){await db.addParty({'id':newId(),'name':name.text.trim(),'type':type,'phone':phone.text,'address':address.text,'initial_balance':double.tryParse(balance.text)??0,'created_at':DateTime.now().toIso8601String()});await refresh();}
  }
  Widget field(TextEditingController c,String label,{bool number=false})=>Padding(padding:const EdgeInsets.only(bottom:10),child:TextField(controller:c,keyboardType:number?const TextInputType.numberWithOptions(decimal:true):TextInputType.text,decoration:InputDecoration(labelText:label)));
  Future<void> newInvoice() async {
    if(products.isEmpty){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('أضف صنفاً للمخزون أولاً')));return;}
    String type='SALE',selected=products.first['id'].toString(); String invoiceWarehouse=warehouses.any((w)=>w['id'].toString()==selectedWarehouseId && w['is_active']==1)?selectedWarehouseId:'warehouse_main'; final partyController=TextEditingController(),qty=TextEditingController(text:'1'),price=TextEditingController(text:products.first['price'].toString()),paid=TextEditingController(text:'0'),tax=TextEditingController(text:'0');
    final chosen=<Map<String,dynamic>>[];
    final ok=await showDialog<bool>(context:context,builder:(c)=>StatefulBuilder(builder:(c,set)=>AlertDialog(title:const Text('إنشاء فاتورة'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
      DropdownButtonFormField<String>(initialValue:type,decoration:const InputDecoration(labelText:'نوع الفاتورة'),items:const [DropdownMenuItem(value:'SALE',child:Text('مبيعات')),DropdownMenuItem(value:'SUPPLY',child:Text('مشتريات'))],onChanged:(v)=>set(()=>type=v??'SALE')),
      field(partyController,'اسم العميل / المورد'),
      DropdownButtonFormField<String>(initialValue:invoiceWarehouse,decoration:const InputDecoration(labelText:'مستودع الفاتورة'),items:warehouses.where((w)=>w['is_active']==1).map((w)=>DropdownMenuItem(value:w['id'].toString(),child:Text(w['name'].toString()))).toList(),onChanged:(v)=>set(()=>invoiceWarehouse=v??invoiceWarehouse)),
      DropdownButtonFormField<String>(initialValue:selected,decoration:const InputDecoration(labelText:'الصنف'),items:products.map((p)=>DropdownMenuItem(value:p['id'].toString(),child:Text('${p['name']} • ${money(p['price'])}'))).toList(),onChanged:(v)=>set(() { selected=v??selected; final chosenProduct=products.firstWhere((p)=>p['id']==selected); price.text=chosenProduct['price'].toString(); })),
      field(qty,'الكمية',number:true),field(price,'سعر الوحدة',number:true),field(tax,'الضريبة %',number:true),field(paid,'المبلغ المدفوع',number:true),
      OutlinedButton.icon(onPressed:(){final p=products.firstWhere((x)=>x['id']==selected);set(()=>chosen.add({'product_id':selected,'quantity':double.tryParse(qty.text)??1,'price':double.tryParse(price.text)??(p['price'] as num).toDouble(),'discount':0}));ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تمت إضافة الصنف للفاتورة')));},icon:const Icon(Icons.add),label:const Text('إضافة الصنف المحدد')),
      Text('الأصناف المضافة: ${chosen.length}')
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('إلغاء')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('حفظ الفاتورة'))])));
    if(ok==true&&chosen.isNotEmpty){try{await db.createInvoice(type:type,partyId:parties.firstWhere((p)=>p['name'].toString().trim()==partyController.text.trim(),orElse:()=> <String,Object?>{})['id']?.toString(),partyName:partyController.text.trim().isEmpty?(type=='SALE'?'عميل نقدي':'مورد'):partyController.text.trim(),items:chosen,paid:double.tryParse(paid.text)??0,taxRate:double.tryParse(tax.text)??0,warehouseId:invoiceWarehouse);await refresh();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تم حفظ الفاتورة والقيد المحاسبي')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}}
  }
  Future<void> backup() async {
    final action=await showModalBottomSheet<String>(context:context,builder:(c)=>SafeArea(child:Column(mainAxisSize:MainAxisSize.min,children:[ListTile(leading:const Icon(Icons.upload_file),title:const Text('إنشاء نسخة احتياطية'),onTap:()=>Navigator.pop(c,'export')),ListTile(leading:const Icon(Icons.restore),title:const Text('استعادة نسخة احتياطية'),onTap:()=>Navigator.pop(c,'import'))])));
    if(action=='export'){
      final data=await db.exportAll(),dir=await getTemporaryDirectory(),file=File('${dir.path}/nasser-soft-backup.json');
      await file.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      await Share.shareXFiles([XFile(file.path)],text:'نسخة احتياطية من ناصر سوفت');
    } else if(action=='import'){
      final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);
      if(result!=null){try{final bytes=result.files.single.bytes??await File(result.files.single.path!).readAsBytes();await db.importAll(jsonDecode(utf8.decode(bytes)) as Map<String,dynamic>);await refresh();if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('تمت استعادة النسخة الاحتياطية')));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('فشلت الاستعادة: $e')));}}
    }
  }
}
