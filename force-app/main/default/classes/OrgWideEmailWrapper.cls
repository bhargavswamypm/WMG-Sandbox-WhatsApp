public class OrgWideEmailWrapper {
    @AuraEnabled public Id id;
    @AuraEnabled public String address;
    @AuraEnabled public String displayName;

    public OrgWideEmailWrapper(Id id, String address, String displayName) {
        this.id = id;
        this.address = address;
        this.displayName = displayName;
    }
}