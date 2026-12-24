import Testing
import MitraCore

@Test func chartPreservesSignedValuesAndLabels() throws {
    let chart = try #require(ChartRequest("Plot profit: North India -23.5, South=42, West 0"))
    #expect(chart.title == "profit")
    #expect(chart.bars.map(\.label) == ["North India", "South", "West"])
    #expect(chart.bars.map(\.value) == [-23.5, 42, 0])
}

@Test func chartRejectsPartialOrInvalidData() {
    for line in ["chart: a 12", "plot: a NaN, b 1", "chart: a 1, b ?, c 10", "why: x 1, y 2"] {
        #expect(ChartRequest(line) == nil)
    }
}
