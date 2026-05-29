public with sharing class OpportunityStageMappingController {
    // Simple DTOs used for JSON mapping
    public class ContactDTO {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        public ContactDTO(Id i, String n){ id = i; name = n; }
    }
    public class StageRowDTO {
        @AuraEnabled public String stageName;
        @AuraEnabled public List<ContactDTO> contacts;
        public StageRowDTO(String s) { stageName = s; contacts = new List<ContactDTO>(); }
    }
    public class MappingInput {
        @AuraEnabled public String stageName;
        @AuraEnabled public List<Id> contactIds;
    }

    // Return picklist values for Opportunity.StageName
    @AuraEnabled(cacheable=true)
    public static List<String> getOpportunityStageNames() {
        List<String> vals = new List<String>();
        Schema.DescribeFieldResult fr = Opportunity.StageName.getDescribe();
        for (Schema.PicklistEntry pe : fr.getPicklistValues()) {
            if (pe.isActive()) vals.add(pe.getValue());
        }
        return vals;
    }

    // Return existing mappings for a given Opportunity grouped by StageName
    @AuraEnabled(cacheable=true)
    public static List<StageRowDTO> getMappings(Id opportunityId) {
        if (opportunityId == null) return new List<StageRowDTO>();
        List<Opportunity_Stage_Alert__c> maps = [
            SELECT Id, Opp_Stage__c, Contact__c, Contact__r.Name
            FROM Opportunity_Stage_Alert__c
            WHERE Opportunity__c = :opportunityId
            ORDER BY Opp_Stage__c, Contact__r.Name
        ];
        Map<String, StageRowDTO> mapByStage = new Map<String, StageRowDTO>();
        for (Opportunity_Stage_Alert__c m : maps) {
            String stage = m.Opp_Stage__c;
            if (!mapByStage.containsKey(stage)) mapByStage.put(stage, new StageRowDTO(stage));
            if (m.Contact__c != null) {
                mapByStage.get(stage).contacts.add(new ContactDTO(m.Contact__c, m.Contact__r != null ? m.Contact__r.Name : ''));
            }
        }
        return new List<StageRowDTO>(mapByStage.values());
    }

    // Search contacts by name (only WMG_Team Record Type)
@AuraEnabled(cacheable=true)
public static List<Contact> searchContacts(String searchKey) {
    if (String.isBlank(searchKey)) {
        return new List<Contact>();
    }

    Id wmgRecordTypeId = Schema.SObjectType.Contact.getRecordTypeInfosByDeveloperName().get('WMG_Team__c').getRecordTypeId();

    return [
        SELECT Id, Name, Email 
        FROM Contact 
        WHERE RecordTypeId = :wmgRecordTypeId
        AND Name LIKE :('%' + searchKey + '%')
        ORDER BY Name
        LIMIT 10
    ];
}


    // Save mappings and send email to mapped contacts
    @AuraEnabled
    public static void saveMappings(Id opportunityId, List<MappingInput> inputs) {
        if (opportunityId == null) {
            throw new AuraHandledException('Opportunity Id is required.');
        }
        if (inputs == null) return;

        Set<String> stagesToReplace = new Set<String>();
        for (MappingInput mi : inputs) {
            if (mi.stageName != null) stagesToReplace.add(mi.stageName);
        }

        // Delete existing mapping records for these stages
        if (!stagesToReplace.isEmpty()) {
            List<Opportunity_Stage_Alert__c> toDelete = [
                SELECT Id FROM Opportunity_Stage_Alert__c
                WHERE Opportunity__c = :opportunityId
                AND Opp_Stage__c IN :stagesToReplace
            ];
            if (!toDelete.isEmpty()) delete toDelete;
        }

        // Prepare inserts
        List<Opportunity_Stage_Alert__c> toInsert = new List<Opportunity_Stage_Alert__c>();
        for (MappingInput mi : inputs) {
            if (mi.contactIds == null || mi.contactIds.isEmpty()) continue;
            for (Id cId : mi.contactIds) {
                Opportunity_Stage_Alert__c rec = new Opportunity_Stage_Alert__c();
                rec.Opportunity__c = opportunityId;
                rec.Opp_Stage__c = mi.stageName;
                rec.Contact__c = cId;
                toInsert.add(rec);
            }
        }

        if (!toInsert.isEmpty()) {
            insert toInsert;

            // ✅ Send Email Notification to Contacts
            sendEmailNotifications(toInsert);
        }
    }

    // Helper method to send email notifications
    private static void sendEmailNotifications(List<Opportunity_Stage_Alert__c> alerts) {
        // Query Contact email + Opportunity name
        Map<Id, Opportunity> oppMap = new Map<Id, Opportunity>();
        Map<Id, Contact> contactMap = new Map<Id, Contact>();

        Set<Id> oppIds = new Set<Id>();
        Set<Id> contactIds = new Set<Id>();

        for (Opportunity_Stage_Alert__c a : alerts) {
            oppIds.add(a.Opportunity__c);
            contactIds.add(a.Contact__c);
        }

        if (!oppIds.isEmpty()) {
            oppMap = new Map<Id, Opportunity>([
                SELECT Id, Name FROM Opportunity WHERE Id IN :oppIds
            ]);
        }

        if (!contactIds.isEmpty()) {
            contactMap = new Map<Id, Contact>([
                SELECT Id, Name, Email FROM Contact WHERE Id IN :contactIds
            ]);
        }

        List<Messaging.SingleEmailMessage> emails = new List<Messaging.SingleEmailMessage>();
        for (Opportunity_Stage_Alert__c a : alerts) {
            Contact con = contactMap.get(a.Contact__c);
            Opportunity opp = oppMap.get(a.Opportunity__c);

            if (con != null && String.isNotBlank(con.Email)) {
                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
                mail.setToAddresses(new String[] { con.Email });
                mail.setSubject('Stage Assignment Notification');
                mail.setPlainTextBody(
                    'Hello ' + con.Name + ',\n\n' +
                    'You have been assigned to the "' + a.Opp_Stage__c + '" stage for Opportunity "' +
                    (opp != null ? opp.Name : 'N/A') + '".\n\n' +
                    'Thank you,\nSalesforce Notification System'
                );
                emails.add(mail);
            }
        }

        if (!emails.isEmpty()) {
            Messaging.sendEmail(emails);
        }
    }
}