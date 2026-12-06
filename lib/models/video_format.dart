enum VideoFormat {
  shortVertical,
  longHorizontal;

  String get label => switch (this) {
        VideoFormat.shortVertical => 'SHORT VIDEO',
        VideoFormat.longHorizontal => 'LONG VIDEO',
      };

  String get aspectLabel => switch (this) {
        VideoFormat.shortVertical => '9:16',
        VideoFormat.longHorizontal => '16:9',
      };

  int get width => switch (this) {
        VideoFormat.shortVertical => 1080,
        VideoFormat.longHorizontal => 1920,
      };

  int get height => switch (this) {
        VideoFormat.shortVertical => 1920,
        VideoFormat.longHorizontal => 1080,
      };

  int get fps => 30;
}
