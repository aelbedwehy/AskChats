import Foundation

/// Decides how the dates of one file are written, from all of them together.
enum ExportDates {
    static func possibleOrders(_ headers: [ExportHeader]) -> [ExportDateOrder] {
        let yearFirst = headers.count { $0.date.firstDigits == 4 }
        if yearFirst * 2 > headers.count { return [.yearMonthDay] }
        let dated = headers.filter { $0.date.firstDigits != 4 }
        let fitting = [ExportDateOrder.dayMonthYear, .monthDayYear].filter { order in
            dated.allSatisfy { month($0, order) <= 12 }
        }
        guard fitting.count == 2 else { return fitting }
        // Days and months that are always equal read the same either way.
        if dated.allSatisfy({ $0.date.first == $0.date.second }) { return [.dayMonthYear] }
        // An export runs forwards in time; an order that keeps jumping back is the wrong one.
        let forwards = fitting.filter { runsForwards(dated, $0) }
        return forwards.count == 1 ? forwards : fitting
    }

    /// The order to read with: the user's, else the only or the most common one.
    static func choose(_ headers: [ExportHeader], possible: [ExportDateOrder], wanted: ExportDateOrder?) -> ExportDateOrder {
        if let wanted { return wanted }
        if let first = possible.first { return first }
        let dayFirst = headers.count { $0.date.second <= 12 }
        let monthFirst = headers.count { $0.date.first <= 12 }
        return monthFirst > dayFirst ? .monthDayYear : .dayMonthYear
    }

    static func time(_ header: ExportHeader, _ order: ExportDateOrder) -> ExportLocalTime {
        let (a, b, c, digits) = header.date
        var year: Int, month: Int, day: Int
        if digits == 4 {
            (year, month, day) = (a, b, c)
        } else {
            year = c < 100 ? 2000 + c : c
            (day, month) = order == .monthDayYear ? (b, a) : (a, b)
            // A stray line in the other order is read the only way it can be.
            if month > 12 { swap(&day, &month) }
        }
        return ExportLocalTime(
            year: year, month: month, day: day, hour: header.hour, minute: header.minute, second: header.second)
    }

    private static func month(_ header: ExportHeader, _ order: ExportDateOrder) -> Int {
        order == .monthDayYear ? header.date.first : header.date.second
    }

    private static func runsForwards(_ headers: [ExportHeader], _ order: ExportDateOrder) -> Bool {
        var previous = Int.min
        for header in headers {
            let time = time(header, order)
            let day = time.year * 372 + time.month * 31 + time.day
            // Late deliveries can step back a day.
            if previous != Int.min, day < previous - 1 { return false }
            previous = day
        }
        return true
    }
}
