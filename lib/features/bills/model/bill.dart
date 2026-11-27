import 'package:my_sauda/features/sauda/model/sauda.dart';
import 'bill_calculator.dart';
import 'bill_firm.dart';
import 'bill_format.dart';

// `third` is the role in a third-party bill, where a co-broker pays the whole brokerage.
enum BillSide { buyer, seller, third }

BillSide? _sideFromName(String? name) => switch (name) {
      'buyer' => BillSide.buyer,
      'seller' => BillSide.seller,
      'third' => BillSide.third,
      _ => null,
    };

extension BillSideX on BillSide {
  String get label => switch (this) {
        BillSide.buyer => 'Buyer',
        BillSide.seller => 'Seller',
        BillSide.third => 'Third Party',
      };

  String get counterPartyLabel => switch (this) {
        BillSide.buyer => 'Seller',
        BillSide.seller => 'Buyer',
        BillSide.third => 'Buyer / Seller',
      };

  String partyIdOf(Sauda s) => switch (this) {
        BillSide.buyer => s.buyerPartyId,
        BillSide.seller => s.sellerPartyId,
        BillSide.third => s.thirdPartyId ?? '',
      };

  double savedBrokerageOf(Sauda s) => switch (this) {
        BillSide.buyer => s.buyerSideBrokerage,
        BillSide.seller => s.sellerSideBrokerage,
        BillSide.third => s.thirdPartySideBrokerage,
      };
}

// Bills saved before the rate became text stored it as a number under another key.
String? _legacyRate(dynamic value) => value is num
    ? (value % 1 == 0 ? value.toInt().toString() : value.toString())
    : null;

class BillLine {
  final String id;
  final String? saudaId;
  // The role the billed party played in this sauda; decides the rate and which PDF column holds the party.
  final BillSide side;
  final DateTime date;
  final String saudaNumber;
  final String itemName;
  final String counterParty;
  // Names as they were on the sauda, so the PDF can fill its Buyer/Seller/Third Party columns.
  final String buyerName;
  final String sellerName;
  final String thirdPartyName;
  final double quantityQuintals;
  // Free text as typed on the sauda; only a plain number is ever converted.
  final String? saleRate;
  final double brokerageRatePerQuintal;
  final double? savedAmount;

  const BillLine({
    required this.id,
    this.saudaId,
    required this.side,
    required this.date,
    required this.saudaNumber,
    required this.itemName,
    required this.counterParty,
    this.buyerName = '',
    this.sellerName = '',
    this.thirdPartyName = '',
    required this.quantityQuintals,
    this.saleRate,
    required this.brokerageRatePerQuintal,
    this.savedAmount,
  });

  // The amount comes from what was saved on the sauda for this side; the rate shown is worked back from it.
  factory BillLine.fromSauda(Sauda s, BillSide side) {
    final buyer = s.buyerPartyName ?? '';
    final seller = s.sellerPartyName ?? '';
    final quintals = BillCalculator.toQuintals(s.quantity, s.unitName);
    final amount = side.savedBrokerageOf(s);
    return BillLine(
      id: s.id,
      saudaId: s.id,
      side: side,
      date: s.saudaDate,
      saudaNumber: s.saudaNumber,
      itemName: s.itemName ?? '',
      counterParty: switch (side) {
        BillSide.buyer => seller,
        BillSide.seller => buyer,
        BillSide.third => '$buyer / $seller',
      },
      buyerName: buyer,
      sellerName: seller,
      thirdPartyName: s.thirdPartyName ?? '',
      quantityQuintals: quintals,
      saleRate: s.ratePerQuintal.isEmpty ? null : s.ratePerQuintal,
      brokerageRatePerQuintal: quintals > 0 ? amount / quintals : 0,
      savedAmount: amount,
    );
  }

  factory BillLine.fromJson(
    Map<String, dynamic> json, {
    BillSide fallbackSide = BillSide.buyer,
    String billPartyName = '',
  }) {
    final side = _sideFromName(json['side'] as String?) ?? fallbackSide;
    final counterParty = json['counter_party'] as String? ?? '';
    // Rows saved before the names were stored only know the billed party and the other side.
    final isBuyer = side == BillSide.buyer;
    return BillLine(
      id: json['id'] as String,
      saudaId: json['sauda_id'] as String?,
      side: side,
      date: DateTime.parse(json['date'] as String),
      saudaNumber: json['sauda_number'] as String? ?? '',
      itemName: json['item_name'] as String? ?? '',
      counterParty: counterParty,
      buyerName: json['buyer_name'] as String? ??
          (isBuyer ? billPartyName : counterParty),
      sellerName: json['seller_name'] as String? ??
          (isBuyer ? counterParty : billPartyName),
      thirdPartyName: json['third_party_name'] as String? ?? '',
      quantityQuintals: (json['quantity_quintals'] as num).toDouble(),
      saleRate: json['sale_rate'] as String? ??
          _legacyRate(json['sale_rate_per_quintal']),
      brokerageRatePerQuintal:
          (json['brokerage_rate_per_quintal'] as num?)?.toDouble() ?? 0,
      savedAmount: (json['brokerage_amount'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sauda_id': saudaId,
        'side': side.name,
        'date': date.toIso8601String(),
        'sauda_number': saudaNumber,
        'item_name': itemName,
        'counter_party': counterParty,
        'buyer_name': buyerName,
        'seller_name': sellerName,
        'third_party_name': thirdPartyName,
        'quantity_quintals': quantityQuintals,
        'sale_rate': saleRate,
        'brokerage_rate_per_quintal': brokerageRatePerQuintal,
        'brokerage_amount': brokerageAmount,
      };

  double? get numericSaleRate => parseNumericRate(saleRate);

  double get quantityTons => BillCalculator.toTons(quantityQuintals);

  double get brokeragePerTon =>
      BillCalculator.ratePerTon(brokerageRatePerQuintal);

  // A printed bill keeps the amount it was printed with, whatever the formula does later.
  double get brokerageAmount =>
      savedAmount ??
      BillCalculator.amount(quantityQuintals, brokerageRatePerQuintal);

  // A buyer/seller row is 0 on purpose when a third party pays the brokerage.
  bool get isCoveredByThirdParty =>
      side != BillSide.third && thirdPartyName.isNotEmpty;

  bool get hasRateWarning =>
      brokerageRatePerQuintal <= 0 && !isCoveredByThirdParty;

  // Who else was on the sauda, from the point of view of the billed party.
  String get partiesSummary => switch (side) {
        BillSide.buyer => [
            'Seller: $sellerName',
            if (thirdPartyName.isNotEmpty) 'Third Party: $thirdPartyName',
          ].join(' · '),
        BillSide.seller => [
            'Buyer: $buyerName',
            if (thirdPartyName.isNotEmpty) 'Third Party: $thirdPartyName',
          ].join(' · '),
        BillSide.third => 'Buyer: $buyerName · Seller: $sellerName',
      };

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return saudaNumber.toLowerCase().contains(q) ||
        itemName.toLowerCase().contains(q) ||
        counterParty.toLowerCase().contains(q) ||
        thirdPartyName.toLowerCase().contains(q) ||
        formatBillDate(date).contains(q);
  }

  BillLine withRate(double rate) => BillLine(
        id: id,
        saudaId: saudaId,
        side: side,
        date: date,
        saudaNumber: saudaNumber,
        itemName: itemName,
        counterParty: counterParty,
        buyerName: buyerName,
        sellerName: sellerName,
        thirdPartyName: thirdPartyName,
        quantityQuintals: quantityQuintals,
        saleRate: saleRate,
        brokerageRatePerQuintal: rate,
      );

  BillLine frozen() => BillLine(
        id: id,
        saudaId: saudaId,
        side: side,
        date: date,
        saudaNumber: saudaNumber,
        itemName: itemName,
        counterParty: counterParty,
        buyerName: buyerName,
        sellerName: sellerName,
        thirdPartyName: thirdPartyName,
        quantityQuintals: quantityQuintals,
        saleRate: saleRate,
        brokerageRatePerQuintal: brokerageRatePerQuintal,
        savedAmount: brokerageAmount,
      );
}

class BillTotals {
  final double totalQuintals;
  final double totalTons;
  final double totalBrokerage;

  const BillTotals({
    required this.totalQuintals,
    required this.totalTons,
    required this.totalBrokerage,
  });

  factory BillTotals.of(List<BillLine> lines) {
    final quintals = lines.fold<double>(0, (a, l) => a + l.quantityQuintals);
    final brokerage = lines.fold<double>(0, (a, l) => a + l.brokerageAmount);
    return BillTotals(
      totalQuintals: quintals,
      totalTons: BillCalculator.toTons(quintals),
      totalBrokerage: BillCalculator.round2(brokerage),
    );
  }

  factory BillTotals.fromJson(Map<String, dynamic> json) => BillTotals(
        totalQuintals: (json['total_quintals'] as num).toDouble(),
        totalTons: (json['total_tons'] as num).toDouble(),
        totalBrokerage: (json['total_brokerage'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'total_quintals': totalQuintals,
        'total_tons': totalTons,
        'total_brokerage': totalBrokerage,
      };
}

class Bill {
  static const int schemaVersion = 1;

  final String billNumber;
  final String userId;
  final String partyId;
  final String partyName;
  final String partyCode;
  final String partyAddress;
  final String partyPanGstin;
  final BillFirm firm;
  final DateTime billDate;
  final DateTime? rangeStart;
  final DateTime? rangeEnd;
  final List<BillLine> lines;
  final BillTotals totals;
  final DateTime createdAt;

  const Bill({
    required this.billNumber,
    required this.userId,
    required this.partyId,
    required this.partyName,
    required this.partyCode,
    this.partyAddress = '',
    this.partyPanGstin = '',
    required this.firm,
    required this.billDate,
    this.rangeStart,
    this.rangeEnd,
    required this.lines,
    required this.totals,
    required this.createdAt,
  });

  factory Bill.create({
    String billNumber = '',
    required String userId,
    required String partyId,
    required String partyName,
    required String partyCode,
    String partyAddress = '',
    String partyPanGstin = '',
    required BillFirm firm,
    required DateTime billDate,
    DateTime? rangeStart,
    DateTime? rangeEnd,
    required List<BillLine> lines,
  }) {
    final frozen = lines.map((l) => l.frozen()).toList();
    return Bill(
      billNumber: billNumber,
      userId: userId,
      partyId: partyId,
      partyName: partyName,
      partyCode: partyCode,
      partyAddress: partyAddress,
      partyPanGstin: partyPanGstin,
      firm: firm,
      billDate: billDate,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      lines: frozen,
      totals: BillTotals.of(frozen),
      createdAt: DateTime.now(),
    );
  }

  factory Bill.fromJson(Map<String, dynamic> json) {
    // Bills saved before mixed buyer/seller bills carried one side for the whole bill.
    final legacySide = _sideFromName(json['side'] as String?);
    final lines = (json['lines'] as List)
        .map((e) => BillLine.fromJson(
              e as Map<String, dynamic>,
              fallbackSide: legacySide ?? BillSide.buyer,
              billPartyName: json['party_name'] as String? ?? '',
            ))
        .toList();
    final totals = json['totals'] != null
        ? BillTotals.fromJson(json['totals'] as Map<String, dynamic>)
        : BillTotals.of(lines);
    return Bill(
      billNumber: json['bill_number'] as String,
      userId: json['user_id'] as String,
      partyId: json['party_id'] as String,
      partyName: json['party_name'] as String? ?? '',
      partyCode: json['party_code'] as String? ?? '',
      partyAddress: json['party_address'] as String? ?? '',
      partyPanGstin: json['party_pan_gstin'] as String? ?? '',
      firm: json['firm'] != null
          ? BillFirm.fromJson(json['firm'] as Map<String, dynamic>)
          : const BillFirm(),
      billDate: DateTime.parse(json['bill_date'] as String),
      rangeStart: json['range_start'] != null
          ? DateTime.parse(json['range_start'] as String)
          : null,
      rangeEnd: json['range_end'] != null
          ? DateTime.parse(json['range_end'] as String)
          : null,
      lines: lines,
      totals: totals,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'schema_version': schemaVersion,
        'bill_number': billNumber,
        'user_id': userId,
        'party_id': partyId,
        'party_name': partyName,
        'party_code': partyCode,
        'party_address': partyAddress,
        'party_pan_gstin': partyPanGstin,
        'firm': firm.toJson(),
        'bill_date': billDate.toIso8601String(),
        'range_start': rangeStart?.toIso8601String(),
        'range_end': rangeEnd?.toIso8601String(),
        'lines': lines.map((l) => l.toJson()).toList(),
        'totals': totals.toJson(),
        'created_at': createdAt.toIso8601String(),
      };

  // Name shown to the user when printing or sharing, e.g. AGT_Foods_India_Pvt_Ltd_BILL-0001.
  bool get isThirdPartyBill => lines.any((l) => l.side == BillSide.third);

  String get shareName {
    final party = partyName
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return party.isEmpty ? billNumber : '${party}_$billNumber';
  }

  String get sharePdfFileName => '$shareName.pdf';
}
