/// The owner's life areas as the UI groups them (Bugün stacks, area colours).
///
/// Wire sources fold into these: `time_block.category` (`rest` → personal)
/// and `task.area` (`meeting` → work, `idea` → personal).
enum LifeArea {
  work,
  course,
  gym,
  nutrition,
  personal;

  static LifeArea fromBlockCategory(String wire) => switch (wire) {
    'work' => work,
    'course' => course,
    'gym' => gym,
    _ => personal,
  };

  static LifeArea fromTaskArea(String wire) => switch (wire) {
    'work' || 'meeting' => work,
    'course' => course,
    'gym' => gym,
    'nutrition' => nutrition,
    _ => personal,
  };
}
