/// How many of [count] things stand side by side where there is room for
/// [most] of them: no more rows than needed, and those as even as can be. Four
/// go two by two rather than as three and one.
int perRow(int count, {required int most}) {
  if (count <= most) return count < 1 ? 1 : count;
  final rows = (count / most).ceil();
  return (count / rows).ceil();
}
