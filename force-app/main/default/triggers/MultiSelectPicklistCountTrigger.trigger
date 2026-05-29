trigger MultiSelectPicklistCountTrigger on Account (
    before insert,
    before update
) {
    MultiSelectPicklistCountHandler.updateCount(
        Trigger.new,
        Trigger.oldMap
    );
}