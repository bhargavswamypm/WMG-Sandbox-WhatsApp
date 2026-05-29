@IsTest
public class MultiSelectPicklistCountHandlerTest {

    // Utility method to fetch picklist values safely
    private static List<String> getPicklistValues(Integer count) {
        List<String> values = new List<String>();

        Schema.DescribeFieldResult dfr =
            Account.WMG_Group__c.getDescribe();

        for (Schema.PicklistEntry pe : dfr.getPicklistValues()) {
            if (values.size() < count) {
                values.add(pe.getValue()); // VALUE, not label
            }
        }
        return values;
    }

    @IsTest
    static void testInsert() {
        List<String> vals = getPicklistValues(3);

        Account rec = new Account(
            Name = 'Test Record',
            WMG_Group__c = String.join(vals, ';')
        );
        insert rec;

        rec = [
            SELECT WMG_Group_Count__c
            FROM Account
            WHERE Id = :rec.Id
        ];

        System.assertEquals(3, rec.WMG_Group_Count__c);
    }

    @IsTest
    static void testUpdate() {
        List<String> initialVals = getPicklistValues(2);
        List<String> updatedVals = getPicklistValues(4);

        Account rec = new Account(
            Name = 'Test Record 2',
            WMG_Group__c = String.join(initialVals, ';')
        );
        insert rec;

        rec.WMG_Group__c = String.join(updatedVals, ';');
        update rec;

        rec = [
            SELECT WMG_Group_Count__c
            FROM Account
            WHERE Id = :rec.Id
        ];

        System.assertEquals(4, rec.WMG_Group_Count__c);
    }

    @IsTest
    static void testBlankValue() {
        Account rec = new Account(
            Name = 'Blank Test'
        );
        insert rec;

        rec = [
            SELECT WMG_Group_Count__c
            FROM Account
            WHERE Id = :rec.Id
        ];

        System.assertEquals(0, rec.WMG_Group_Count__c);
    }
}