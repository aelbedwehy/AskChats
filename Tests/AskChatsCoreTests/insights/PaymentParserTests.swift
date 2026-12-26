import Foundation
import Testing
@testable import AskChatsCore

struct InsightParserCase: CustomTestStringConvertible, Sendable {
    var label: String
    var text: String
    var from: PaymentEvidence
    /// `nil` means the text is not a payment.
    var amount: Decimal?
    var currency = "EGP"
    var provider: PaymentProvider = .other
    var reference: String?
    var confidence: PaymentConfidence?
    var testDescription: String { label }
}

private func receipt(
    _ label: String, _ text: String, _ amount: Decimal?, _ provider: PaymentProvider = .other, ref: String? = nil,
    currency: String = "EGP", sure confidence: PaymentConfidence? = nil
) -> InsightParserCase {
    InsightParserCase(
        label: label, text: text, from: .screenshot, amount: amount, currency: currency, provider: provider,
        reference: ref, confidence: confidence)
}

private func said(
    _ label: String, _ text: String, _ amount: Decimal?, _ provider: PaymentProvider = .other, ref: String? = nil,
    currency: String = "EGP", sure confidence: PaymentConfidence? = nil
) -> InsightParserCase {
    InsightParserCase(
        label: label, text: text, from: .claimed, amount: amount, currency: currency, provider: provider,
        reference: ref, confidence: confidence)
}

let insightParserCases: [InsightParserCase] = [
    receipt("InstaPay English", """
        InstaPay
        Your transaction was successful
        1,500.50 EGP
        Reference Number 412233445566
        From test.user@instapay
        To Example Shop
        26 Dec 2026 10:15 PM
        """, 1500.50, .instaPay, ref: "412233445566", sure: .high),
    receipt("InstaPay Arabic with Arabic digits", """
        انستاباي
        تم التحويل بنجاح
        المبلغ ١٬٥٠٠٫٥٠ جنيه
        الرقم المرجعي ٤١٢٢٣٣٤٤٥٥٦٧
        من test@instapay
        الى محل التجربة
        """, 1500.50, .instaPay, ref: "412233445567", sure: .high),
    receipt("reference under its label", """
        InstaPay
        Money sent successfully
        Transfer Amount
        250 EGP
        Reference Number
        900800700600
        """, 250, .instaPay, ref: "900800700600", sure: .high),
    receipt("currency on its own line", "InstaPay\nTransaction Successful\n3,000\nEGP\nRef: 55667788990", 3000, .instaPay, ref: "55667788990", sure: .high),
    receipt("amount before currency symbol ج.م", "تم تحويل ٧٥٠ ج.م بنجاح\nانستاباي", 750, .instaPay, sure: .medium),
    receipt("L.E. prefix", "Transfer successful\nL.E. 900\nTo Sample Store", 900, sure: .medium),
    receipt("Vodafone Cash SMS style", """
        فودافون كاش
        تم تحويل 500 جنيه لرقم 01000000000 بنجاح
        مصاريف الخدمة 1 جنيه
        رصيدك الحالي 2300.75 جنيه
        رقم العملية 012345678901
        """, 500, .vodafoneCash, ref: "012345678901", sure: .high),
    receipt("Vodafone received in English", "Vodafone Cash\nYou received 1200 EGP from 01000000001\nTransaction ID: 7788990011", 1200, .vodafoneCash, ref: "7788990011", sure: .high),
    receipt("Orange Cash", "أورنج كاش\nتم التحويل بنجاح\nالمبلغ: 320 جنيه", 320, .orangeCash, sure: .medium),
    receipt("Etisalat Cash", "e& cash\nMoney sent\nAmount EGP 410\nTransaction ID 1234567890", 410, .etisalatCash, ref: "1234567890", sure: .high),
    receipt("bank transfer", "CIB\nBank Transfer\nAmount: EGP 12,000.00\nTransaction Reference FT26360ABCDE\nStatus Completed", 12000, .bankTransfer, ref: "FT26360ABCDE", sure: .high),
    receipt("Arabic bank transfer", "البنك الأهلي المصري\nتحويل بنكي\nقيمة التحويل ٥٬٠٠٠ جم\nتم التحويل بنجاح", 5000, .bankTransfer, sure: .medium),
    receipt("dot thousands", "InstaPay\nSuccessful\n2.500 EGP", 2500, .instaPay, sure: .medium),
    receipt("comma decimals", "InstaPay\nSuccessful\nEGP 99,95", 99.95, .instaPay, sure: .medium),
    receipt("fee listed beside amount", "InstaPay\nSuccessful\nFees 5 EGP\nAmount 800 EGP", 800, .instaPay, sure: .medium),
    receipt("fee heading above its figure", "InstaPay\nSuccessful\nAmount\n600 EGP\nFees\n3 EGP", 600, .instaPay, sure: .medium),
    receipt("dollar amount", "Bank transfer successful\nAmount USD 150\nReference ABC1234567", 150, .bankTransfer, ref: "ABC1234567", currency: "USD", sure: .high),
    receipt("no currency written", "InstaPay\nTransaction successful\nAmount 640\nReference 123123123123", 640, .instaPay, ref: "123123123123", sure: .medium),
    receipt("review screen not yet done", "InstaPay\nSend Money\nAmount 500 EGP\nConfirm", 500, .instaPay, sure: .low),
    receipt("fee called processing fee", "InstaPay\nSuccessful\nAmount 700 EGP\nProcessing fee 2 EGP", 700, .instaPay, sure: .medium),
    receipt("failed", "InstaPay\nTransaction failed\n500 EGP\nReference 111122223333", nil),
    receipt("declined", "Transfer declined\nEGP 200", nil),
    receipt("pending", "InstaPay\nYour transfer is pending\n500 EGP", nil),
    receipt("failed in Arabic", "انستاباي\nفشلت العملية\nالمبلغ ٥٠٠ جنيه", nil),
    receipt("not completed in Arabic", "لم تتم العملية\nتحويل ٣٠٠ جنيه\nرصيدك غير كافي", nil),
    receipt("payment request", "InstaPay\nMoney request\nAhmed requests 500 EGP", nil),
    receipt("payment request in Arabic", "انستاباي\nطلب تحويل\n٥٠٠ جنيه", nil),
    receipt("price list", "أسعار الاشتراك\nشهر 500 جنيه\n3 شهور 1200 جنيه\nالدفع فودافون كاش", nil),
    receipt("offer with instructions", "Offer 750 EGP\nSend to InstaPay 01000000000", nil),
    receipt("order number only", "Your order #45871236 is on the way\nOrder total items 3", nil),
    receipt("order with a price", "Order 5521\nTotal 450 EGP\nDelivery tomorrow", nil),
    receipt("phone numbers", "Call us\n01012345678\n+20 100 000 0000", nil),
    receipt("transfer word and a phone only", "تحويل المكالمات على 01012345678", nil),
    receipt("quote", "Price quote\nWebsite design 5,000 EGP", nil),
    receipt("a number alone", "500", nil),
    receipt("no numbers", "InstaPay\nTransaction successful", nil),
    said("claim in Arabic", "حولتلك ٥٠٠", 500, .other, sure: .low),
    said("claim with currency", "انا حولت ٢٠٠ جنيه", 200, .other, sure: .low),
    said("claim naming InstaPay", "تم التحويل ٧٥٠ على انستاباي", 750, .instaPay, sure: .low),
    said("claim with reference", "حولت 900 فودافون كاش رقم العملية 4455667788", 900, .vodafoneCash, ref: "4455667788", sure: .medium),
    said("claim in Franco", "ana 7awelt 350 delwa2ty", 350),
    said("claim in Franco with df3t", "df3t 600 geneh", 600),
    said("claim in English", "I just transferred 1,000 EGP", 1000),
    said("sent with currency", "بعتلك ٣٠٠ ج", 300),
    said("paid in English", "paid 450", 450),
    said("thanks before the claim", "thank you I paid 450", 450),
    said("claim with and", "وحولنا ٤٠٠ امبارح", 400),
    said("Franco hawelt", "hawelt 550", 550),
    said("claim after a greeting", "مساء الخير\nدفعت 250 جنيه", 250),
    said("currency in the next sentence", "حولت لحضرتك. المبلغ 800 جنيه", 800),
    said("question", "حولت ٥٠٠؟", nil),
    said("asking to pay", "ممكن تحولي ٥٠٠ جنيه", nil),
    said("condition", "لو حولت ٥٠٠ هبعتلك", nil),
    said("denial", "مش حولت 500 لسه", nil),
    said("negated verb", "انا ما حولتش 500", nil),
    said("plan", "هحول ٥٠٠ بكرة", nil),
    said("instruction", "حول على 01012345678 مبلغ 500 جنيه", nil),
    said("pictures sent", "بعتلك 3 صور", nil),
    said("times sent", "انا بعتلك 25 مرة", nil),
    said("english sent files", "I sent 40 photos yesterday", nil),
    said("sent a phone number", "بعتلك الرقم 01012345678", nil),
    said("address", "بعت الأوردر على عمارة 25", nil),
    said("sent the year", "I paid in 2026", nil),
    said("price question", "المبلغ كام؟ 500 ولا 600", nil),
    said("price statement", "السعر 500 جنيه", nil),
    said("not paid in English", "I haven't paid the 500 EGP", nil),
    said("failed claim", "حولت 500 بس العملية فشلت", nil),
]

@Suite struct InsightPaymentParserTests {
    @Test(arguments: insightParserCases)
    func reads(_ example: InsightParserCase) throws {
        let parsed = PaymentParser.parse(example.text, from: example.from, timeZone: .gmt)
        guard let amount = example.amount else {
            #expect(parsed == nil)
            return
        }
        let payment = try #require(parsed)
        #expect(payment.amount == amount)
        #expect(payment.currency == example.currency)
        #expect(payment.provider == example.provider)
        #expect(payment.reference == example.reference)
        if let confidence = example.confidence { #expect(payment.confidence == confidence) }
        #expect(!payment.reasons.isEmpty)
    }

    @Test func readsTheDateAndBothSides() throws {
        let english = try #require(PaymentParser.parse(
            "InstaPay\nSuccessful\n100 EGP\nFrom: Test Sender\nTo\nExample Shop\n26 Dec 2026, 10:15 PM",
            from: .screenshot, timeZone: .gmt))
        #expect(english.sender == "Test Sender")
        #expect(english.receiver == "Example Shop")
        #expect(english.paidAt == ISO8601DateFormatter().date(from: "2026-12-26T22:15:00Z"))

        let arabic = try #require(PaymentParser.parse(
            "تم التحويل بنجاح\n١٠٠ جنيه\nمن أحمد التجريبي\nإلى محل المثال\n٢٦ ديسمبر ٢٠٢٦ ٠٩:٠٥ ص",
            from: .screenshot, timeZone: .gmt))
        #expect(arabic.sender == "أحمد التجريبي")
        #expect(arabic.receiver == "محل المثال")
        #expect(arabic.paidAt == ISO8601DateFormatter().date(from: "2026-12-26T09:05:00Z"))

        let numeric = try #require(PaymentParser.parse(
            "Transfer successful\n100 EGP\n05/01/2027", from: .screenshot, timeZone: .gmt))
        #expect(numeric.paidAt == ISO8601DateFormatter().date(from: "2027-01-05T00:00:00Z"))
    }

    @Test func amountsWithSeparators() {
        let examples: [(String, Decimal?)] = [
            ("1500", 1500), ("1,500", 1500), ("1,500.50", 1500.50), ("1.500,50", 1500.50), ("500,5", 500.5),
            ("12,345,678", 12_345_678), ("0.50", 0.5), ("0100", nil), ("01012345678", nil), ("1,50,0", nil),
            ("123456789012", nil), ("0", nil),
        ]
        for (text, value) in examples { #expect(PaymentAmounts.value(of: text) == value, "\(text)") }
    }

    @Test func hugeAndOddTextsAreHarmless() {
        let long = String(repeating: "تحويل 500 جنيه ", count: 20_000)
        _ = PaymentParser.parse(long, from: .screenshot)
        for text in ["", "\u{200F}\u{200F}", "((((", "EGP", "ﷺ 5 EGP"] {
            #expect(PaymentParser.parse(text, from: .claimed) == nil)
        }
    }
}
