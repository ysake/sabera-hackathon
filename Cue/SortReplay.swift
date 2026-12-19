#if targetEnvironment(simulator)
import SwiftUI

struct SortReplay: View {
    @State private var mode = SortMode.phone
    @State private var sessions: [SortMode: Sorting] = [:]
    var body: some View {
        NavigationStack {
            SortPanel(commands: nil, captureClient: nil, mode: $mode, sessions: $sessions)
        }.preferredColorScheme(.light)
    }
}

struct ReplayRack: View {
    let scan: (String) -> Void
    @State private var code = ""
    @State private var caption = "商品をスキャンします"
    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image("SabakeruLogo").resizable().scaledToFit().frame(width: 142)
                Spacer()
                Text("模擬スキャン").font(.caption.bold()).foregroundStyle(.secondary)
            }
            ForEach([["A1","B1","C1"],["A2","B2","C2"]], id: \.self) { row in
                HStack {
                    ForEach(row, id: \.self) { id in
                        let selected = code == "S" + id
                        Text(id).font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(selected ? .white : .black)
                            .background(selected ? Color.inkOrange : .workSurface, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            Text(caption).font(.headline)
        }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
        .task {
            for (wait, value, label) in [
                (2,"P03","商品 P03 を読み取り"),
                (4,"SC2","棚 C2 は間違い。上の棚へ"),
                (4,"SC1","棚 C1 で照合完了"),
                (3,"SB1","別の棚 B1 を読むと再案内"),
                (4,"SC1","棚 C1 を再確認。完了は1件"),
                (3,"P01","次の商品 P01 を読み取り"),
                (3,"SB2","棚 B2 で照合完了")
            ] {
                do { try await Task.sleep(for: .seconds(wait)) } catch { return }
                code = value
                caption = label
                scan(value)
            }
        }
    }
}
#endif
