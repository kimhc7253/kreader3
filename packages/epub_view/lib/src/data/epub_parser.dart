import 'package:epub_view/src/data/epub_cfi_reader.dart';
import 'package:html/dom.dart' as dom;

import 'models/paragraph.dart';

export 'package:epubx/epubx.dart' hide Image;

List<EpubChapter> parseChapters(EpubBook epubBook) =>
    epubBook.Chapters!.fold<List<EpubChapter>>(
      [],
      (acc, next) {
        acc.add(next);
        next.SubChapters!.forEach(acc.add);
        return acc;
      },
    );

List<dom.Element> convertDocumentToElements(dom.Document document) =>
    document.getElementsByTagName('body').first.children;

List<dom.Element> _removeAllDiv(List<dom.Element> elements) {
  final List<dom.Element> result = [];

  for (final node in elements) {
    if (node.localName == 'div' && node.children.length > 1) {
      result.addAll(_removeAllDiv(node.children));
    } else {
      result.add(node);
    }
  }

  return result;
}

ParseParagraphsResult parseParagraphs(
  List<EpubChapter> chapters,
  EpubContent? content,
) {
  String? filename = '';
  // Cache parsed elements per file so anchor-based sub-chapters can search them
  List<dom.Element> cachedElmList = [];
  int fileStartIndex = 0; // absolute paragraph index where current file started
  final List<int> chapterIndexes = [];
  final paragraphs = chapters.fold<List<Paragraph>>(
    [],
    (acc, next) {
      final isNewFile = filename != next.ContentFileName;
      if (isNewFile) {
        filename = next.ContentFileName;
        fileStartIndex = acc.length;
        final document = EpubCfiReader().chapterDocument(next);
        if (document != null) {
          final result = convertDocumentToElements(document);
          cachedElmList = _removeAllDiv(result);
        } else {
          cachedElmList = [];
        }
      }

      if (next.Anchor == null) {
        chapterIndexes.add(acc.length);
        if (isNewFile) {
          acc.addAll(cachedElmList
              .map((element) => Paragraph(element, chapterIndexes.length - 1)));
        }
        return acc;
      } else {
        // Search in cached elements (works even for same-file sub-chapters)
        final index = cachedElmList.indexWhere(
          (elm) => elm.outerHtml.contains(
            'id="${next.Anchor}"',
          ),
        );
        if (index == -1) {
          chapterIndexes.add(acc.length);
          if (isNewFile) {
            acc.addAll(cachedElmList.map(
                (element) => Paragraph(element, chapterIndexes.length - 1)));
          }
          return acc;
        }

        // Correct absolute index: file start + anchor element index within file
        chapterIndexes.add(fileStartIndex + index);
        if (isNewFile) {
          acc.addAll(cachedElmList.map(
              (element) => Paragraph(element, chapterIndexes.length - 1)));
        }
        return acc;
      }
    },
  );

  return ParseParagraphsResult(paragraphs, chapterIndexes);
}

class ParseParagraphsResult {
  ParseParagraphsResult(this.flatParagraphs, this.chapterIndexes);

  final List<Paragraph> flatParagraphs;
  final List<int> chapterIndexes;
}
