import AccessLensCore
import SwiftUI

struct WhatIfView: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Page { Note(model.l.comingSoon) }
  }
}
