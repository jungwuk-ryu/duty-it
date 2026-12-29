import ContactsUI
import Flutter
import UIKit

/// Lets people pick whom to call over `com.dutyit.app/contacts`. The system's own picker shows them
/// their contacts and hands over the one number, so the app asks for no permission and sees none of
/// the others.
final class DuitContacts: NSObject {
  private static let shared = DuitContacts()

  private var answer: FlutterResult?

  static func attach(to messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "com.dutyit.app/contacts", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "pick" else { return result(FlutterMethodNotImplemented) }
        shared.pick(result)
      }
  }

  /// Answers nil when the person left without picking.
  private func pick(_ result: @escaping FlutterResult) {
    guard answer == nil, let screen = UIViewController.frontmost else { return result(nil) }
    let picker = CNContactPickerViewController()
    picker.delegate = self
    picker.presentationController?.delegate = self
    picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
    picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
    // Whoever has more than one number is opened, for one of them to be picked.
    picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
    answer = result
    screen.present(picker, animated: true)
  }

  private func finish(_ contact: CNContact? = nil, _ number: CNPhoneNumber? = nil) {
    guard let answer else { return }
    self.answer = nil
    guard let contact, let number else { return answer(nil) }
    let names = CNContactFormatter.descriptorForRequiredKeys(for: .fullName)
    let name = contact.areKeysAvailable([names])
      ? CNContactFormatter.string(from: contact, style: .fullName) : nil
    answer(["name": name ?? "", "number": number.stringValue])
  }
}

extension DuitContacts: CNContactPickerDelegate, UIAdaptivePresentationControllerDelegate {
  func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
    finish(contact, contact.phoneNumbers.first?.value)
  }

  func contactPicker(_ picker: CNContactPickerViewController, didSelect property: CNContactProperty)
  {
    finish(property.contact, property.value as? CNPhoneNumber)
  }

  func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
    finish()
  }

  /// Swiped away.
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish()
  }
}
