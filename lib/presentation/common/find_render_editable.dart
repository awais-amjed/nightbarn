import 'package:flutter/rendering.dart';

/// The laid-out text of the field at or under [node], for measuring where a
/// stretch of it was drawn; null before it has one.
RenderEditable? findRenderEditable(RenderObject? node) {
  if (node == null) return null;
  if (node is RenderEditable) return node;
  RenderEditable? found;
  node.visitChildren((child) => found ??= findRenderEditable(child));
  return found;
}
