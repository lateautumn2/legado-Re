import 'package:core_domain/core_domain.dart';

abstract interface class ChapterRepository {
  Future<List<BookChapter>> listChapters(String bookId);
  Future<BookChapter?> getChapter(String bookId, int index);
  Future<String?> getChapterContent(String bookId, int index);
  Future<void> replaceChapters(String bookId, List<BookChapter> chapters);
}

class InMemoryChapterRepository implements ChapterRepository {
  InMemoryChapterRepository({Map<String, List<BookChapter>>? initialChapters})
      : _chaptersByBook = <String, List<BookChapter>>{
          for (final entry in (initialChapters ?? defaultSeedChapters).entries)
            entry.key: List<BookChapter>.from(entry.value),
        };

  final Map<String, List<BookChapter>> _chaptersByBook;

  static final Map<String, List<BookChapter>> defaultSeedChapters =
      <String, List<BookChapter>>{
    'book-santi': const <BookChapter>[
      BookChapter(
        id: 'book-santi:0',
        bookId: 'book-santi',
        index: 0,
        title: '第 1 章 科学边界',
        url: 'local://book-santi/0',
        content:
            '清晨的微光穿过百叶窗，在桌面留下一道道极细的几何线条。物理学家们聚集在小型讨论室内，试图解释近半年来高能粒子对撞实验中出现的离散结果。\n\n'
            '当理论模型在宏观尺度上依然严丝合缝，却在最深层的微观碰撞中失去确定性时，人们不得不怀疑观测者之外是否存在另一种规律。那些被打印出来的散点图安静地躺在悬浮卡片似的文件夹中，仿佛一封尚未拆封的信。\n\n'
            '窗外的城市渐渐苏醒，街道上的车流与电车轨道交织出规则的声响。没有人能想到，一份看似枯燥的实验记录，会成为此后数个世纪人类文明命运的分水岭。\n\n'
            '在阅读器完成 M2 本地内核重构之后，这段示例文本由真实 TextPainter 分页引擎按屏幕宽高、字号、行距与页边距动态排布；轻触右侧或向左滑动即可顺滑进入下一页与下一章。',
      ),
      BookChapter(
        id: 'book-santi:1',
        bookId: 'book-santi',
        index: 1,
        title: '第 2 章 台球桌与射手',
        url: 'local://book-santi/1',
        content:
            '如果有一位神枪手在靶子上每隔十厘米打出一个洞，生活在靶面上的二维生物经过长期观察，就会总结出一条伟大的宇宙定律：空间中每隔十厘米必然存在一个洞。\n\n'
            '农场主每天十一点都会准时给火鸡喂食，于是火鸡中的科学家宣布了一条恒定不变的真理：每天上午十一点，宇宙就会降下食物。直到感恩节的早晨到来。\n\n'
            '这两则寓言被反复提起，每一次重读都会带来截然不同的寒意。科学究竟是在发现宇宙永恒不变的基石，还是仅仅记录下农场主日常习惯的一角。',
      ),
      BookChapter(
        id: 'book-santi:2',
        bookId: 'book-santi',
        index: 2,
        title: '第 3 章 黑暗森林的注脚',
        url: 'local://book-santi/2',
        content:
            '夜空像一块深沉的墨色绒布，星光只是极细微的针孔。当你站在足够安静的高处仰望银河，时间的尺度会被拉长到令人失语的程度。\n\n'
            '生存是文明的第一需要；文明不断增长和扩张，但宇宙中的物质总量保持不变。从这两条最朴素的公理出发，所有复杂宏大的叙事都沿着极简的逻辑线条展开。\n\n'
            '你可以在本应用左上角书架点击“导入”，选择手机或本地存储中的 TXT / EPUB 电子书，立刻用这套分页引擎阅读真实文本内容。',
      ),
    ],
    'book-guimi': const <BookChapter>[
      BookChapter(
        id: 'book-guimi:0',
        bookId: 'book-guimi',
        index: 0,
        title: '第 1 章 绯红',
        url: 'local://book-guimi/0',
        content:
            '痛！好痛！头仿佛裂成了无数瓣，周明瑞迷迷糊糊地睁开双眼，看见的却是一盏略显陌生的煤气灯与斑驳的木桌。\n\n'
            '窗外悬着一轮大得出奇的绯红之月，冷清的光辉洒在写满笔记的牛皮纸上。记忆的碎片与眼前的书桌慢慢重合。\n\n'
            '当前书目可在 M3 接入在线书源，也可以直接搭配本地章节缓存使用。',
      ),
      BookChapter(
        id: 'book-guimi:1',
        bookId: 'book-guimi',
        index: 1,
        title: '第 2 章 情况',
        url: 'local://book-guimi/1',
        content:
            '整理过书桌上的笔记与零钱后，克莱恩开始仔细核对昨日的行程记录。每一条细小的线索都被整理得井井有条，就像极简线条卡片上的结构化笔记。',
      ),
    ],
    'book-changan': const <BookChapter>[
      BookChapter(
        id: 'book-changan:0',
        bookId: 'book-changan',
        index: 0,
        title: '第 1 章 荔枝使',
        url: 'local://book-changan/0',
        content:
            '大唐天宝十四载的春天来得格外急促。李善德怎么也想不到，自己在长安上林署熬了半辈子，临到头竟然接下了一桩将鲜荔枝从岭南运往长安的差事。\n\n'
            '所谓“一骑红尘妃子笑”，落在具体的驿站里程、竹筒保鲜和马匹接力上，全都是密密麻麻的算账与推演。',
      ),
      BookChapter(
        id: 'book-changan:1',
        bookId: 'book-changan',
        index: 1,
        title: '第 2 章 算学与驿道',
        url: 'local://book-changan/1',
        content:
            '他把岭南至长安的五千里山川拆解成一页页里程表，用最细密的算筹推演每一段水陆换乘的时间成本，绝不放过任何一处冗余损耗。',
      ),
    ],
    'audio-ming': const <BookChapter>[
      BookChapter(
        id: 'audio-ming:0',
        bookId: 'audio-ming',
        index: 0,
        title: '第 1 集 童年',
        url: 'local://audio-ming/0',
        content:
            '我们的故事要从公元 1328 年说起。那一年十月，在安徽凤阳的一个普通农家里，诞生了一位日后改变整个时代走向的人物。\n\n'
            '点击屏幕中央唤出底部控制卡即可切换至 TTS 听书栏。',
      ),
      BookChapter(
        id: 'audio-ming:1',
        bookId: 'audio-ming',
        index: 1,
        title: '第 2 集 起义风云',
        url: 'local://audio-ming/1',
        content:
            '元末的饥荒与动荡迫使无数普通人走上未知的道路，从皇觉寺的小和尚到统率千军万马的统帅，历史的齿轮开始缓缓加速。',
      ),
    ],
  };

  @override
  Future<List<BookChapter>> listChapters(String bookId) async {
    final list = _chaptersByBook[bookId];
    if (list == null) {
      return const <BookChapter>[];
    }
    return List<BookChapter>.unmodifiable(list);
  }

  @override
  Future<BookChapter?> getChapter(String bookId, int index) async {
    final list = _chaptersByBook[bookId];
    if (list == null || index < 0 || index >= list.length) {
      return null;
    }
    return list[index];
  }

  @override
  Future<String?> getChapterContent(String bookId, int index) async {
    final chapter = await getChapter(bookId, index);
    return chapter?.content;
  }

  @override
  Future<void> replaceChapters(String bookId, List<BookChapter> chapters) async {
    _chaptersByBook[bookId] = List<BookChapter>.from(chapters);
  }
}
