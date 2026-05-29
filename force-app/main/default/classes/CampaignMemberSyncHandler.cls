public class CampaignMemberSyncHandler {

    /* ================= CAMPAIGN MEMBER CREATE ================= */
    public static void onCampaignMemberInsert(List<CampaignMember> newCMs) {

        Set<Id> leadIds = new Set<Id>();
        Set<Id> contactIds = new Set<Id>();

        for (CampaignMember cm : newCMs) {
            if (cm.LeadId != null) leadIds.add(cm.LeadId);
            if (cm.ContactId != null) contactIds.add(cm.ContactId);
        }

        if (!leadIds.isEmpty()) syncFromLeads(leadIds);
        if (!contactIds.isEmpty()) syncFromContacts(contactIds);
    }

    /* ================= LEAD ================= */
    public static void syncFromLeads(Set<Id> leadIds) {

        Map<Id, Lead> leadMap = new Map<Id, Lead>([
            SELECT Industry1__c, Designation1__c, Company__c, Email__c
            FROM Lead
            WHERE Id IN :leadIds
        ]);

        List<CampaignMember> cms = [
            SELECT Id, LeadId
            FROM CampaignMember
            WHERE LeadId IN :leadIds
        ];

        for (CampaignMember cm : cms) {
            Lead l = leadMap.get(cm.LeadId);
            if (l != null) {
                cm.Industry1__c     = l.Industry1__c;
                cm.Designation1__c  = l.Designation1__c;
                cm.Company_Name1__c = l.Company__c;
                cm.Email__c         = l.Email__c;
            }
        }
        if (!cms.isEmpty()) update cms;
    }

    /* ================= CONTACT + PERSON ACCOUNT ================= */
    public static void syncFromContacts(Set<Id> contactIds) {

        Map<Id, Contact> conMap = new Map<Id, Contact>([
            SELECT Email,
                   Industry__c,
                   Designation__c,
                   Company_Name__c,
                   IsPersonAccount,
                   Account.Industry__c,
                   Account.Designation__c,
                   Account.Company_Name__c,
                   Account.Email__c
            FROM Contact
            WHERE Id IN :contactIds
        ]);

        List<CampaignMember> cms = [
            SELECT Id, ContactId
            FROM CampaignMember
            WHERE ContactId IN :contactIds
        ];

        for (CampaignMember cm : cms) {
            Contact c = conMap.get(cm.ContactId);
            if (c == null) continue;

            if (c.IsPersonAccount) {
                // ✅ Person Account → Account fields
                cm.Industry1__c     = c.Account.Industry__c;
                cm.Designation1__c  = c.Account.Designation__c;
                cm.Company_Name1__c = c.Account.Company_Name__c;
                cm.Email__c         = c.Account.Email__c;
            } else {
                // ✅ Business Contact → Contact fields
                cm.Industry1__c     = c.Industry__c;
                cm.Designation1__c  = c.Designation__c;
                cm.Company_Name1__c = c.Company_Name__c;
                cm.Email__c         = c.Email;
            }
        }

        if (!cms.isEmpty()) update cms;
    }

    /* ================= PERSON ACCOUNT UPDATE ================= */
    public static void syncFromPersonAccounts(Set<Id> accountIds) {

        List<Contact> cons = [
            SELECT Id
            FROM Contact
            WHERE AccountId IN :accountIds
            AND IsPersonAccount = true
        ];

        Set<Id> contactIds = new Set<Id>();
        for (Contact c : cons) contactIds.add(c.Id);

        if (!contactIds.isEmpty()) {
            syncFromContacts(contactIds);
        }
    }
}