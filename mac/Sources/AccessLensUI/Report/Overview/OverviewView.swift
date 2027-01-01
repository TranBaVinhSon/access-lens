import AccessLensCore
import SwiftUI

struct OverviewView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Page {
      AgentSummaryCard()
      Note(model.l.comingSoon)
      AskSection(limit: 3, linksToChanges: true)
    }
  }
}
