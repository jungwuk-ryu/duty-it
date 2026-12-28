/// What somebody's own item is made to look like.
enum OwnLook {
  /// Blown up and lit like the items of the app.
  soft('so', '말랑하게', '통통한 3D로'),
  photo('ph', '사진 그대로', '모양만 오려요'),
  pixel('px', '픽셀', '32×32칸');

  const OwnLook(this.code, this.label, this.note);

  /// As the account knows it.
  final String code;
  final String label;
  final String note;

  /// Null for a look of a later version of the app: its picture is shown as it
  /// is.
  static OwnLook? fromCode(Object? code) =>
      values.where((look) => look.code == code).firstOrNull;
}
