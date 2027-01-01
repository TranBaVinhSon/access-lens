import AccessLensCore
import SwiftUI

struct ServicesView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Page { Note(model.l.comingSoon) }
  }
}

struct ServiceSheet: View {
  @Environment(AppModel.self) private var model
  let id: NodeID

  var body: some View {
    SheetFrame(model.report?.name(id, model.l) ?? "") {
      if let node = model.report?.node(id) { AvatarView(node, size: 40) }
    } content: {
      Note(model.l.comingSoon)
    }
  }
}
