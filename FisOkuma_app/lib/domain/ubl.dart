import 'models/company.dart';
import 'models/document.dart';
import 'money.dart';

/// Birim adı → UN/ECE kodu.
const unitCodes = {'Adet': 'C62', 'Kg': 'KGM', 'Lt': 'LTR', 'Metre': 'MTR', 'Saat': 'HUR', 'Gün': 'DAY', 'Paket': 'PA'};

String _esc(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

String _n(double v) => r2(v).toStringAsFixed(2);
String _d2(int v) => v.toString().padLeft(2, '0');

/// "Cadde no, İlçe/İl" adresinden ilçe ve il; bulunamazsa "-".
(String, String) _district(String address) {
  final last = address.split(',').last.trim();
  final parts = last.split('/');
  if (parts.length == 2 && parts[0].trim().isNotEmpty && parts[1].trim().isNotEmpty) {
    return (parts[0].trim(), parts[1].trim());
  }
  return ('-', '-');
}

String _party(String tag, {required String name, required String taxId, required String address, required String taxOffice}) {
  final scheme = taxId.length == 11 ? 'TCKN' : 'VKN';
  final (district, city) = _district(address);
  final person = scheme == 'TCKN'
      ? () {
          final words = name.trim().split(RegExp(r'\s+'));
          final family = words.length > 1 ? words.removeLast() : '';
          return '<cac:Person><cbc:FirstName>${_esc(words.join(' '))}</cbc:FirstName><cbc:FamilyName>${_esc(family)}</cbc:FamilyName></cac:Person>';
        }()
      : '';
  return '''
  <cac:$tag>
    <cac:Party>
      <cac:PartyIdentification><cbc:ID schemeID="$scheme">${_esc(taxId)}</cbc:ID></cac:PartyIdentification>
      ${scheme == 'VKN' ? '<cac:PartyName><cbc:Name>${_esc(name)}</cbc:Name></cac:PartyName>' : ''}
      <cac:PostalAddress>
        <cbc:StreetName>${_esc(address.isEmpty ? '-' : address)}</cbc:StreetName>
        <cbc:CitySubdivisionName>${_esc(district)}</cbc:CitySubdivisionName>
        <cbc:CityName>${_esc(city)}</cbc:CityName>
        <cac:Country><cbc:Name>Türkiye</cbc:Name></cac:Country>
      </cac:PostalAddress>
      <cac:PartyTaxScheme><cac:TaxScheme><cbc:Name>${_esc(taxOffice.isEmpty ? '-' : taxOffice)}</cbc:Name></cac:TaxScheme></cac:PartyTaxScheme>
      $person
    </cac:Party>
  </cac:$tag>''';
}

String _taxTotal(double vat, List<(double base, double vat, int rate)> subs) => '''
  <cac:TaxTotal>
    <cbc:TaxAmount currencyID="TRY">${_n(vat)}</cbc:TaxAmount>
${subs.map((s) => '''    <cac:TaxSubtotal>
      <cbc:TaxableAmount currencyID="TRY">${_n(s.$1)}</cbc:TaxableAmount>
      <cbc:TaxAmount currencyID="TRY">${_n(s.$2)}</cbc:TaxAmount>
      <cbc:Percent>${s.$3}</cbc:Percent>
      <cac:TaxCategory><cac:TaxScheme><cbc:Name>KDV</cbc:Name><cbc:TaxTypeCode>0015</cbc:TaxTypeCode></cac:TaxScheme></cac:TaxCategory>
    </cac:TaxSubtotal>''').join('\n')}
  </cac:TaxTotal>''';

/// UBL-TR 1.2 fatura XML'i (imzasız). Mali mühür/imza ve gönderim entegratör ya da GİB portalında yapılır.
String ublInvoice(Doc d, Company seller) {
  final t = d.day;
  final base = d.baseTotal;
  final vat = d.vatTotal;
  final lines = <String>[];
  for (var i = 0; i < d.items.length; i++) {
    final it = d.items[i];
    lines.add('''
  <cac:InvoiceLine>
    <cbc:ID>${i + 1}</cbc:ID>
    <cbc:InvoicedQuantity unitCode="${unitCodes[it.unit] ?? 'C62'}">${it.qty}</cbc:InvoicedQuantity>
    <cbc:LineExtensionAmount currencyID="TRY">${_n(it.base)}</cbc:LineExtensionAmount>
${_taxTotal(it.vat, [(it.base, it.vat, it.rate)]).replaceAll('\n  ', '\n    ')}
    <cac:Item><cbc:Name>${_esc(it.name)}</cbc:Name></cac:Item>
    <cac:Price><cbc:PriceAmount currencyID="TRY">${it.price}</cbc:PriceAmount></cac:Price>
  </cac:InvoiceLine>''');
  }
  return '''<?xml version="1.0" encoding="UTF-8"?>
<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
  xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
  xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
  <cbc:UBLVersionID>2.1</cbc:UBLVersionID>
  <cbc:CustomizationID>TR1.2</cbc:CustomizationID>
  <cbc:ProfileID>${d.type == DocType.eInvoice ? 'TEMELFATURA' : 'EARSIVFATURA'}</cbc:ProfileID>
  <cbc:ID>${_esc(d.number ?? '')}</cbc:ID>
  <cbc:CopyIndicator>false</cbc:CopyIndicator>
  <cbc:UUID>${d.ettn ?? ''}</cbc:UUID>
  <cbc:IssueDate>${t.year}-${_d2(t.month)}-${_d2(t.day)}</cbc:IssueDate>
  <cbc:IssueTime>${_d2(d.createdAt.hour)}:${_d2(d.createdAt.minute)}:00</cbc:IssueTime>
  <cbc:InvoiceTypeCode>SATIS</cbc:InvoiceTypeCode>
${d.note == null || d.note!.isEmpty ? '' : '  <cbc:Note>${_esc(d.note!)}</cbc:Note>\n'}  <cbc:DocumentCurrencyCode>TRY</cbc:DocumentCurrencyCode>
  <cbc:LineCountNumeric>${d.items.length}</cbc:LineCountNumeric>
${_party('AccountingSupplierParty', name: seller.name, taxId: seller.taxId, address: seller.address, taxOffice: seller.taxOffice)}
${_party('AccountingCustomerParty', name: d.partyName ?? '', taxId: d.partyTaxId ?? '11111111111', address: d.partyAddress, taxOffice: d.partyTaxOffice)}
${_taxTotal(vat, [for (final l in d.lines) (l.base, l.vat, l.rate)])}
  <cac:LegalMonetaryTotal>
    <cbc:LineExtensionAmount currencyID="TRY">${_n(base)}</cbc:LineExtensionAmount>
    <cbc:TaxExclusiveAmount currencyID="TRY">${_n(base)}</cbc:TaxExclusiveAmount>
    <cbc:TaxInclusiveAmount currencyID="TRY">${_n(base + vat)}</cbc:TaxInclusiveAmount>
    <cbc:AllowanceTotalAmount currencyID="TRY">0.00</cbc:AllowanceTotalAmount>
    <cbc:PayableAmount currencyID="TRY">${_n(base + vat)}</cbc:PayableAmount>
  </cac:LegalMonetaryTotal>
${lines.join('\n')}
</Invoice>
''';
}
