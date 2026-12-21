import SwiftUI
import UIKit
import WebKit

/// Builds printable stage time cards and sends them to AirPrint.
///
/// The layout is a narrow (~80 mm) column, so the same page works on a receipt
/// printer, a normal A4/Letter printer, or "Save to Files" as PDF from the print sheet.
@MainActor
enum ResultPrinter {

    /// Everything printed on one crew's time card.
    struct Slip: Equatable {
        let carNumber: String
        let driver: String
        let coDriver: String
        let carClass: String
        let sectionCode: String
        let sectionName: String
        let distanceKm: Double?
        let startTime: String?
        let finishTime: String?
        let elapsedSeconds: Double?
        let isDnf: Bool
        let isJumpStart: Bool
        let marshalName: String

        var avgSpeedKmh: Double? {
            guard !isDnf, let d = distanceKm, let e = elapsedSeconds, d > 0, e > 0 else { return nil }
            return d * 3600 / e
        }
    }

    /// Merges the car list entry with its recorded time from recent_times (if found).
    static func slip(for car: CarEntry, section: Section?, results: [FFTime], marshalName: String) -> Slip {
        let r = results.first {
            $0.carNumber == car.carNumber &&
            ($0.sectionCode == nil || section == nil || $0.sectionCode == section?.sectionCode)
        }
        let elapsed = Double(car.elapsedSeconds ?? "") ?? Double(r?.elapsedSeconds ?? "")
        let rMarshal = r?.marshalName ?? ""
        return Slip(
            carNumber:      car.carNumber,
            driver:         car.driverName ?? r?.driverName ?? "",
            coDriver:       car.coDriverName ?? "",
            carClass:       car.carClass ?? "",
            sectionCode:    section?.sectionCode ?? r?.sectionCode ?? "",
            sectionName:    section?.sectionName ?? r?.sectionName ?? "",
            distanceKm:     Double(section?.distanceKm ?? r?.distanceKm ?? ""),
            startTime:      car.startTime ?? r?.startTime,
            finishTime:     r?.finishTime ?? r?.ffTime,
            elapsedSeconds: elapsed,
            isDnf:          car.isDnf?.value == true || r?.isDnf.value == true,
            isJumpStart:    r?.isJumpStart.value == true,
            marshalName:    rMarshal.isEmpty ? marshalName : rMarshal
        )
    }

    // MARK: - Printing

    static func printSlip(_ slip: Slip) {
        PrintJob.start(name: "RallyHub \(slip.sectionCode) car \(slip.carNumber)", html: slipHTML(slip))
    }

    static func printSheet(section: Section?, slips: [Slip], marshalName: String) {
        PrintJob.start(name: "RallyHub \(section?.sectionCode ?? "Stage") results",
                       html: sheetHTML(section: section, slips: slips, marshalName: marshalName))
    }

    /// Loads the HTML into an off-screen web view, then hands its print formatter to AirPrint.
    private final class PrintJob: NSObject, WKNavigationDelegate {
        private static var current: PrintJob?
        private let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 640))
        private let name: String

        private init(name: String) { self.name = name }

        static func start(name: String, html: String) {
            let job = PrintJob(name: name)
            current = job
            job.webView.navigationDelegate = job
            job.webView.loadHTMLString(html, baseURL: nil)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let info = UIPrintInfo(dictionary: nil)
            info.outputType = .general
            info.jobName = name
            let controller = UIPrintInteractionController.shared
            controller.printInfo = info
            controller.printFormatter = webView.viewPrintFormatter()
            controller.present(animated: true) { _, _, _ in
                PrintJob.current = nil
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            PrintJob.current = nil
        }
    }

    // MARK: - HTML

    private static let logoDataURI: String = {
        guard let data = UIImage(named: "Logo")?.pngData() else { return "" }
        return "data:image/png;base64," + data.base64EncodedString()
    }()

    private static let css = """
    @page { margin: 8mm; }
    * { box-sizing: border-box; }
    body { margin: 0; font-family: -apple-system, Helvetica, Arial, sans-serif; color: #111418; }
    .card { max-width: 300px; margin: 0 auto; }
    .logo { display: block; width: 180px; margin: 0 auto 6px; }
    .title { text-align: center; font-size: 13px; font-weight: 800; letter-spacing: 3px; margin: 0; }
    .stage { text-align: center; font-size: 13px; color: #333; margin: 4px 0 0; }
    hr { border: none; border-top: 1px dashed #111418; margin: 10px 0; }
    .label { font-size: 10px; font-weight: 700; letter-spacing: 1.5px; color: #555; text-transform: uppercase; }
    .car { text-align: center; }
    .car .num { font-size: 54px; font-weight: 900; line-height: 1; margin: 2px 0 6px; }
    .row { display: flex; justify-content: space-between; font-size: 13px; padding: 2px 0; }
    .row b { font-weight: 700; }
    .mono { font-family: Menlo, Courier, monospace; }
    .time { text-align: center; }
    .time .big { font-size: 40px; font-weight: 900; line-height: 1.1; }
    .status { text-align: center; font-size: 14px; font-weight: 800; letter-spacing: 2px;
              border: 2px solid #111418; padding: 4px; margin-top: 8px; }
    .sign { margin-top: 22px; font-size: 11px; }
    .sign div { border-top: 1px solid #111418; padding-top: 3px; margin-top: 26px; }
    .copy { text-align: center; font-size: 12px; font-weight: 900; letter-spacing: 2px;
            background: #111418; color: #fff; padding: 5px; margin-bottom: 10px;
            -webkit-print-color-adjust: exact; print-color-adjust: exact; }
    .copy small { display: block; font-size: 9px; font-weight: 600; letter-spacing: 1px; }
    .accept { font-size: 11px; font-style: italic; margin-top: 12px; }
    .page-break { break-before: page; page-break-before: always; }
    .cut { text-align: center; font-size: 10px; color: #555; letter-spacing: 2px; margin: 18px 0; }
    .foot { text-align: center; font-size: 10px; color: #555; margin-top: 12px; }
    table { width: 100%; border-collapse: collapse; font-size: 12px; }
    th { text-align: left; font-size: 10px; letter-spacing: 1px; border-bottom: 1px solid #111418; padding: 4px 2px; }
    td { padding: 5px 2px; border-bottom: 1px dotted #999; vertical-align: top; }
    td.r, th.r { text-align: right; }
    .sheet { max-width: 680px; margin: 0 auto; }
    """

    static func slipHTML(_ s: Slip) -> String {
        let status = s.isDnf ? "DID NOT FINISH"
                   : s.isJumpStart ? "JUMP START — PENALTY MAY APPLY"
                   : "PROVISIONAL TIME"
        let time = s.isDnf ? "DNF" : formatElapsed(s.elapsedSeconds)
        let dist = s.distanceKm.map { String(format: " · %.2f km", $0) } ?? ""
        let speed = s.avgSpeedKmh.map { row("Average speed", String(format: "%.1f km/h", $0)) } ?? ""

        let printed = printedAt()

        // One copy of the card; the two copies differ only in their banner and signature block.
        func card(_ banner: String, _ signBlock: String, extraClass: String = "") -> String {
            """
            <div class="card\(extraClass)">
              <div class="copy">\(banner)</div>
              <img class="logo" src="\(logoDataURI)" alt="RallyHub">
              <p class="title">STAGE TIME CARD</p>
              <p class="stage"><b>\(esc(s.sectionCode))</b> · \(esc(s.sectionName))\(dist)</p>
              <hr>
              <div class="car"><div class="label">Car</div><div class="num">#\(esc(s.carNumber))</div></div>
              \(row("Driver", s.driver))
              \(row("Co-driver", s.coDriver))
              \(row("Class", s.carClass))
              <hr>
              \(row("Start", timePart(s.startTime), mono: true))
              \(row("Finish", s.isDnf ? "—" : timePart(s.finishTime), mono: true))
              <div class="time" style="margin-top:8px">
                <div class="label">Stage time</div>
                <div class="big mono">\(esc(time))</div>
              </div>
              \(speed)
              <div class="status">\(esc(status))</div>
              <hr>
              \(row("Marshal", s.marshalName))
              \(row("Printed", printed, mono: true))
              \(signBlock)
              <p class="foot">Results are provisional until confirmed by the Clerk of the Course.<br>RallyHub Live</p>
            </div>
            """
        }

        // Marshal keeps this one, signed by the crew, and hands it to the Clerk of the Course.
        let marshalCopy = card(
            "MARSHAL COPY<small>RETAIN — HAND TO CLERK OF THE COURSE</small>",
            "<p class=\"accept\">We accept the stage time shown above.</p>"
            + "<div class=\"sign\"><div>Driver signature</div><div>Co-driver signature</div></div>"
        )
        // Crew keeps this one, signed by the marshal, as proof of their time.
        let crewCopy = card(
            "CREW COPY<small>KEEP AS PROOF OF YOUR STAGE TIME</small>",
            "<div class=\"sign\"><div>Marshal signature</div></div>",
            extraClass: " page-break"
        )

        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>\(css)</style></head><body>
        \(marshalCopy)
        <div class="cut">✂ — — — — tear here — — — —</div>
        \(crewCopy)
        </body></html>
        """
    }

    static func sheetHTML(section: Section?, slips: [Slip], marshalName: String) -> String {
        let timed = slips.filter { !$0.isDnf && $0.elapsedSeconds != nil }
                         .sorted { ($0.elapsedSeconds ?? 0) < ($1.elapsedSeconds ?? 0) }
        let others = slips.filter { s in !timed.contains(s) }
        let best = timed.first?.elapsedSeconds

        var rows = ""
        for (i, s) in timed.enumerated() {
            let e = s.elapsedSeconds ?? 0
            let gap = (i == 0 || best == nil) ? "" : "+" + formatElapsed(e - (best ?? 0))
            let co = s.coDriver.isEmpty ? "" : "<br><small>\(esc(s.coDriver))</small>"
            rows += "<tr><td>\(i + 1)</td><td><b>#\(esc(s.carNumber))</b></td><td>\(esc(s.driver))\(co)</td>"
                 + "<td class=\"r mono\"><b>\(formatElapsed(e))</b></td><td class=\"r mono\">\(gap)</td>"
                 + "<td class=\"r\">\(s.isJumpStart ? "JUMP" : "OK")</td></tr>"
        }
        for s in others {
            rows += "<tr><td>—</td><td><b>#\(esc(s.carNumber))</b></td><td>\(esc(s.driver))</td>"
                 + "<td class=\"r mono\">—</td><td></td><td class=\"r\">\(s.isDnf ? "DNF" : "—")</td></tr>"
        }
        let dist = Double(section?.distanceKm ?? "").map { String(format: " · %.2f km", $0) } ?? ""

        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>\(css)</style></head><body>
        <div class="sheet">
          <img class="logo" src="\(logoDataURI)" alt="RallyHub">
          <p class="title">STAGE RESULTS</p>
          <p class="stage"><b>\(esc(section?.sectionCode ?? ""))</b> · \(esc(section?.sectionName ?? ""))\(dist)</p>
          <hr>
          <table>
            <tr><th>POS</th><th>CAR</th><th>CREW</th><th class="r">TIME</th><th class="r">GAP</th><th class="r">STATUS</th></tr>
            \(rows)
          </table>
          <hr>
          \(row("Marshal", marshalName))
          \(row("Printed", printedAt(), mono: true))
          <p class="foot">Provisional results — subject to confirmation by the Clerk of the Course.<br>RallyHub Live</p>
        </div>
        </body></html>
        """
    }

    private static func row(_ label: String, _ value: String?, mono: Bool = false) -> String {
        guard let value, !value.isEmpty else { return "" }
        return "<div class=\"row\"><span>\(esc(label))</span><b\(mono ? " class=\"mono\"" : "")>\(esc(value))</b></div>"
    }

    /// "2026-12-21 10:02:15.123456" → "10:02:15.123"
    private static func timePart(_ ts: String?) -> String? {
        guard let ts, !ts.isEmpty else { return nil }
        let chars = Array(ts)
        if chars.count >= 19, chars[10] == " " || chars[10] == "T" {
            return String(chars[11...].prefix(12))
        }
        return String(ts.prefix(12))
    }

    private static func printedAt() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: Date())
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
