public with sharing class OpportunityStageAlertController {

    // Get Opportunity basic info
    @AuraEnabled(cacheable=true)
    public static Opportunity getOpportunityDetails(Id oppId) {
        return [
            SELECT Id, Name, RecordTypeId, RecordType.Name
            FROM Opportunity
            WHERE Id = :oppId
            LIMIT 1
        ];
    }

    // Get Opportunity stage values
    @AuraEnabled(cacheable=true)
    public static List<String> getStagePicklistValues(Id opportunityId) {
        Opportunity opp = [
            SELECT Id, RecordTypeId
            FROM Opportunity
            WHERE Id = :opportunityId
            LIMIT 1
        ];
        Schema.DescribeFieldResult fieldResult = Opportunity.StageName.getDescribe();
        List<String> stages = new List<String>();

        for (Schema.PicklistEntry entry : fieldResult.getPicklistValues()) {
            if (entry.isActive()) {
                stages.add(entry.getValue());
            }
        }
        return stages;
    }

    // Fetch only Rep Contacts
    @AuraEnabled(cacheable=true)
    public static List<Contact> getRepContacts() {
        return [
            SELECT Id, Name
            FROM Contact
            WHERE RecordType.DeveloperName = 'WMG_Team'
            ORDER BY Name
        ];
    }

    // Load existing stage-contact assignments
    @AuraEnabled(cacheable=true)
    public static Map<String, List<Id>> getExistingAssignments(Id oppId) {
        Map<String, List<Id>> stageToContactIds = new Map<String, List<Id>>();

        List<Opportunity_Stage_Alert__c> existingAlerts = [
            SELECT Id, Opp_Stage__c,
                   (SELECT Id, Contact__c FROM Contact_Personnels__r)
            FROM Opportunity_Stage_Alert__c
            WHERE Opportunity__c = :oppId
        ];

        for (Opportunity_Stage_Alert__c alert : existingAlerts) {
            if (String.isNotBlank(alert.Opp_Stage__c)) {
                List<Id> contactIds = new List<Id>();
                for (Contact_Personnel__c cp : alert.Contact_Personnels__r) {
                    if (cp.Contact__c != null) contactIds.add(cp.Contact__c);
                }
                stageToContactIds.put(alert.Opp_Stage__c, contactIds);
            }
        }

        return stageToContactIds.isEmpty() ? new Map<String, List<Id>>() : stageToContactIds;
    }

    // Create or update records
    @AuraEnabled
    public static void createStageAlertRecordsWithContacts(
        Id oppId,
        String recordTypeName,
        Map<String, List<Id>> stageContactsMap
    ) {
        try {
            // Validate input parameters
            if (oppId == null || stageContactsMap == null || stageContactsMap.isEmpty()) {
                throw new AuraHandledException('Missing required data. Ensure Opportunity Id and contact selections are provided.');
            }

            // Fetch DeveloperName for RecordType
            String recordTypeDevName = recordTypeName;
            try {
                RecordType rt = [
                    SELECT DeveloperName
                    FROM RecordType
                    WHERE SObjectType = 'Opportunity'
                    AND Name = :recordTypeName
                    LIMIT 1
                ];
                recordTypeDevName = rt.DeveloperName;
            } catch (Exception e) {
                System.debug('⚠️ Could not resolve DeveloperName: ' + e.getMessage());
            }

            // Fetch existing alerts for this Opportunity
            Map<String, Opportunity_Stage_Alert__c> existingAlerts = new Map<String, Opportunity_Stage_Alert__c>();
            for (Opportunity_Stage_Alert__c osa : [
                SELECT Id, Opp_Stage__c, Opp_Verticals__c
                FROM Opportunity_Stage_Alert__c
                WHERE Opportunity__c = :oppId
            ]) {
                existingAlerts.put(osa.Opp_Stage__c, osa);
            }

            // Prepare to insert only new alerts for stages with selected contacts
            List<Opportunity_Stage_Alert__c> alertsToInsert = new List<Opportunity_Stage_Alert__c>();
            for (String stage : stageContactsMap.keySet()) {
                List<Id> contactIds = stageContactsMap.get(stage);
                if (contactIds == null || contactIds.isEmpty()) {
                    continue;
                }

                if (!existingAlerts.containsKey(stage)) {
                    alertsToInsert.add(new Opportunity_Stage_Alert__c(
                        Opportunity__c = oppId,
                        Opp_Verticals__c = recordTypeDevName,
                        Opp_Stage__c = stage
                    ));
                }
            }

            if (!alertsToInsert.isEmpty()) {
                insert alertsToInsert;
            }

            // Build stage to alert Id map (existing + newly inserted)
            Map<String, Id> stageToAlertId = new Map<String, Id>();
            for (Opportunity_Stage_Alert__c alert : [
                SELECT Id, Opp_Stage__c
                FROM Opportunity_Stage_Alert__c
                WHERE Opportunity__c = :oppId
            ]) {
                stageToAlertId.put(alert.Opp_Stage__c, alert.Id);
            }

            // Delete Contact_Personnel__c records for deselected contacts
            List<Contact_Personnel__c> toDelete = new List<Contact_Personnel__c>();
            for (String stage : stageContactsMap.keySet()) {
                List<Id> selectedContacts = stageContactsMap.get(stage);
                if (selectedContacts == null) {
                    selectedContacts = new List<Id>();
                }

                Id alertId = stageToAlertId.get(stage);
                if (alertId == null) {
                    continue;
                }

                // Query all existing personnel for this stage
                List<Contact_Personnel__c> existingForStage = [
                    SELECT Id, Contact__c
                    FROM Contact_Personnel__c
                    WHERE Opportunity_Stage_Alert__c = :alertId
                ];

                for (Contact_Personnel__c existingCP : existingForStage) {
                    // If this contact is no longer selected, mark for deletion
                    if (!selectedContacts.contains(existingCP.Contact__c)) {
                        toDelete.add(existingCP);
                    }
                }
            }

            if (!toDelete.isEmpty()) {
                delete toDelete;
            }

            // Get all existing Contact_Personnel__c pairs to prevent duplicates
            Set<String> existingPairs = new Set<String>();
            for (Contact_Personnel__c cp : [
                SELECT Id, Opportunity_Stage_Alert__c, Contact__c
                FROM Contact_Personnel__c
                WHERE Opportunity_Stage_Alert__r.Opportunity__c = :oppId
            ]) {
                existingPairs.add(cp.Opportunity_Stage_Alert__c + '-' + cp.Contact__c);
            }

            // Insert new Contact_Personnel__c only for new valid pairs
            List<Contact_Personnel__c> contactsToInsert = new List<Contact_Personnel__c>();

            // Collect all new contact Ids first (to query names in one go)
            Set<Id> allNewContactIds = new Set<Id>();
            for (String stage : stageContactsMap.keySet()) {
                List<Id> contactIds = stageContactsMap.get(stage);
                if (contactIds == null || contactIds.isEmpty()) {
                    continue;
                }

                Id alertId = stageToAlertId.get(stage);
                for (Id contactId : contactIds) {
                    String key = alertId + '-' + contactId;
                    if (!existingPairs.contains(key)) {
                        allNewContactIds.add(contactId);
                    }
                }
            }

            // Query all contacts once for name lookup
            Map<Id, Contact> contactMap = new Map<Id, Contact>(
                [SELECT Id, Name FROM Contact WHERE Id IN :allNewContactIds]
            );

            // Now build the new Contact_Personnel__c list
            for (String stage : stageContactsMap.keySet()) {
                List<Id> contactIds = stageContactsMap.get(stage);
                if (contactIds == null || contactIds.isEmpty()) {
                    continue;
                }

                Id alertId = stageToAlertId.get(stage);
                for (Id contactId : contactIds) {
                    String key = alertId + '-' + contactId;
                    if (!existingPairs.contains(key)) {
                        String contactName = contactMap.containsKey(contactId)
                            ? contactMap.get(contactId).Name
                            : 'Unknown Contact';

                        contactsToInsert.add(new Contact_Personnel__c(
                            Opportunity_Stage_Alert__c = alertId,
                            Contact__c = contactId,
                            Name = contactName
                        ));
                    }
                }
            }

            if (!contactsToInsert.isEmpty()) {
                insert contactsToInsert;
            }

        } catch (Exception e) {
            System.debug('⚠️ Error in createStageAlertRecordsWithContacts: ' + e.getMessage());
            throw new AuraHandledException('Failed to create/update Stage Alert records: ' + e.getMessage());
        }
    }
}