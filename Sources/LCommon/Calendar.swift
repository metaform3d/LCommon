/// Gregorian calendar arithmetic. Months are numbered 1...12.
public enum Gregorian {
    /// Every 4th year, except centuries not divisible by 400 (1900 no, 2000 yes).
    public static func isLeapYear(_ year: Int) -> Bool {
        year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
    }

    public static func daysInYear(_ year: Int) -> Int {
        isLeapYear(year) ? 366 : 365
    }

    /// Days in `month` (1...12) of `year`.
    public static func daysInMonth(_ month: Int, year: Int) -> Int {
        precondition((1...12).contains(month), "month must be 1...12, got \(month)")
        switch month {
        case 2: return isLeapYear(year) ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Days in each month of `year`, January first.
    public static func daysInMonths(year: Int) -> [Int] {
        (1...12).map { daysInMonth($0, year: year) }
    }
}
