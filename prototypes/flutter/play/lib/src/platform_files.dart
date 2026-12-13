/// A file someone chose, read only when asked.
final class PickedFile {
  const PickedFile({
    required this.name,
    required this.folder,
    required this.readText,
  });

  final String name;

  /// Where the next dialog can start. Browsers never say, so it is empty there.
  final String folder;
  final Future<String> Function() readText;
}
