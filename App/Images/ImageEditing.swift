import Foundation
import NovelCore

extension ProjectModel {
  /// The name the writer sees, without touching the disk (window titles). Unnamed pictures read as the panel shows them,
  /// except the added date, which needs the file.
  func imageName(fileName: String) -> String {
    ImageUsage.displayName(fileName: fileName, names: project.images, added: nil)
  }

  /// Write a cropped or turned copy of `fileName` as a new picture named `원래 이름 (편집)` (decision 56) and return its file name.
  /// The original is untouched; which lines point at the copy is the caller's choice. The file is written before its name is saved.
  func makeEditedCopy(of fileName: String, edit: ImageEdit) async -> Result<String, ImageEditRendering.Failure> {
    let store = store
    let names = project.images
    let (result, name) = await Task.detached(priority: .userInitiated) {
      let added = try? store.layout.imageFile(named: fileName).resourceValues(forKeys: [.creationDateKey]).creationDate
      let name = ImageUsage.displayName(fileName: fileName, names: names, added: added)
      return (Result { () throws(ImageEditRendering.Failure) in
        try ImageEditRendering.writeEdited(fileName: fileName, edit: edit, store: store)
      }, name)
    }.value
    if case .success(let copy) = result {
      addImageNames([ImageMeta(id: ImageID(fileName: copy), name: ImageEdit.editedName(name))])
      imageUsage.refreshFiles()
    }
    return result
  }
}

extension ImageEditRendering.Failure {
  var notice: String {
    switch self {
    case .unreadable: "그림을 읽지 못해 자르거나 돌리지 못했어요. 원래 그림은 그대로예요."
    case .writeFailed(let reason): "새 그림을 저장하지 못했어요. 원래 그림은 그대로예요. \(reason)"
    }
  }
}

/// A `자르기·돌리기…` from the body: which picture, and how to put the copy's line in place of that one line.
struct BodyImageEdit: Identifiable {
  let id = UUID()
  let fileName: String
  let place: (String) -> Void
}
