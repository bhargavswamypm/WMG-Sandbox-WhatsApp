public class OpportunityStageNotificationHelper {

    /**
     * Main entry: opportunityId -> oldStage
     */
    public static void sendNotifications(Map<Id, String> opportunityIdToOldStageMap) {
        if (opportunityIdToOldStageMap == null || opportunityIdToOldStageMap.isEmpty()) return;

        // 🔹 Fetch Opportunities
        Map<Id, Opportunity> oppMap = new Map<Id, Opportunity>([
            SELECT Id, Name, StageName, RecordType.DeveloperName,
                   AUM__c, SIP__c, Investment_Type__c, Investment_Amount__c,
                   Proposal_Comment__c, Probability
            FROM Opportunity
            WHERE Id IN :opportunityIdToOldStageMap.keySet()
        ]);

        // 🔹 Collect conditions for matching alert records
        List<String> recordTypeNames = new List<String>();
        for (Opportunity opp : oppMap.values()) {
            if (opp.RecordType != null) {
                recordTypeNames.add(opp.RecordType.DeveloperName);
            }
        }

        // 🔹 Query matching Opportunity_Stage_Alert__c records
        // Match by Opportunity, Opp_Verticals__c (record type), and Opp_Stage__c (new stage)
        List<Opportunity_Stage_Alert__c> matchingAlerts = [
            SELECT Id, Opportunity__c, Opp_Verticals__c, Opp_Stage__c,
                   (SELECT Id, Contact__c, Contact__r.Name, Contact__r.Email FROM Contact_Personnels__r)
            FROM Opportunity_Stage_Alert__c
            WHERE Opportunity__c IN :oppMap.keySet()
              AND Opp_Verticals__c IN :recordTypeNames
        ];

        // 🔹 Group alerts by Opportunity Id for quick lookup
        Map<Id, List<Opportunity_Stage_Alert__c>> oppIdToAlerts = new Map<Id, List<Opportunity_Stage_Alert__c>>();
        for (Opportunity_Stage_Alert__c alert : matchingAlerts) {
            if (!oppIdToAlerts.containsKey(alert.Opportunity__c)) {
                oppIdToAlerts.put(alert.Opportunity__c, new List<Opportunity_Stage_Alert__c>());
            }
            oppIdToAlerts.get(alert.Opportunity__c).add(alert);
        }

        List<Messaging.SingleEmailMessage> emailsToSend = new List<Messaging.SingleEmailMessage>();

        // 🔹 Loop through each changed opportunity
        for (Id oppId : oppMap.keySet()) {
            Opportunity opp = oppMap.get(oppId);
            if (opp == null) continue;

            String newStage = opp.StageName;
            String oldStage = opportunityIdToOldStageMap.get(oppId);
            String recordTypeDevName = opp.RecordType != null ? opp.RecordType.DeveloperName : null;

            // Get all alerts for this Opportunity
            List<Opportunity_Stage_Alert__c> alertsForOpp = oppIdToAlerts.get(oppId);
            if (alertsForOpp == null || alertsForOpp.isEmpty()) {
                System.debug('No matching Opportunity_Stage_Alert__c found for Opp: ' + opp.Name);
                continue;
            }

            // Find alerts where record type & stage match
            for (Opportunity_Stage_Alert__c alert : alertsForOpp) {
                if (alert.Opp_Verticals__c != recordTypeDevName || alert.Opp_Stage__c != newStage) continue;

                if (alert.Contact_Personnels__r == null || alert.Contact_Personnels__r.isEmpty()) {
                    System.debug('No Contact Personnel for alert ' + alert.Id);
                    continue;
                }

                // Build recipient list
                Map<String, String> emailToName = new Map<String, String>();
                for (Contact_Personnel__c cp : alert.Contact_Personnels__r) {
                    if (cp.Contact__r != null && String.isNotBlank(cp.Contact__r.Email)) {
                        emailToName.put(cp.Contact__r.Email.toLowerCase(), cp.Contact__r.Name);
                    }
                }

                if (emailToName.isEmpty()) {
                    System.debug('No valid emails for alert ' + alert.Id);
                    continue;
                }

                // Build & queue emails
                for (String email : emailToName.keySet()) {
                    String name = emailToName.get(email);
                    Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
                    mail.setToAddresses(new List<String>{ email });
                    mail.setSubject('Opportunity Stage Update: ' + opp.Name);

                    String htmlBody = buildEmailBody(name, opp, oldStage);
                    mail.setHtmlBody(htmlBody);
                    mail.setPlainTextBody(htmlBody.replaceAll('<br\\s*/?>', '\n').replaceAll('<[^>]+>', ''));
                    emailsToSend.add(mail);
                }
            }
        }

        // 🔹 Send emails
        if (!emailsToSend.isEmpty()) {
            try {
                Messaging.SendEmailResult[] results = Messaging.sendEmail(emailsToSend);
                for (Integer i = 0; i < results.size(); i++) {
                    if (!results[i].isSuccess()) {
                        System.debug('Email send failed: ' + results[i].getErrors());
                    }
                }
                System.debug('✅ Sent ' + emailsToSend.size() + ' email(s).');
            } catch (Exception e) {
                System.debug('⚠️ Error sending emails: ' + e.getMessage());
            }
        } else {
            System.debug('ℹ️ No emails to send.');
        }
    }

    // 🔹 Build Email Body
    private static String buildEmailBody(String recipientName, Opportunity opp, String oldStage) {
        String baseUrl = System.URL.getOrgDomainUrl().toExternalForm();

        String aum = (opp.AUM__c == null) ? 'N/A' : String.valueOf(opp.AUM__c);
        String sip = (opp.SIP__c == null) ? 'N/A' : String.valueOf(opp.SIP__c);
        String invType = (opp.Investment_Type__c == null) ? 'N/A' : opp.Investment_Type__c;
        String invAmt = (opp.Investment_Amount__c == null) ? 'N/A' : String.valueOf(opp.Investment_Amount__c);
        String proposal = (opp.Proposal_Comment__c == null) ? 'N/A' : opp.Proposal_Comment__c;
        String prob = (opp.Probability == null) ? 'N/A' : String.valueOf(opp.Probability) + '%';

        String contactSalutation = String.isBlank(recipientName) ? '' : ('Hello ' + recipientName + ',<br/><br/>');
        String emailBody = contactSalutation;

        emailBody += 'The stage of <b>' + (opp.Name == null ? 'Opportunity' : opp.Name) + '</b> has changed from <b>' +
                     (oldStage == null ? 'N/A' : oldStage) + '</b> to <b>' + (opp.StageName == null ? 'N/A' : opp.StageName) + '</b>.<br/><br/>';

        emailBody += '<b>Financial Information:</b><br/>';
        emailBody += '<table border="1" cellpadding="6" style="border-collapse: collapse;">';
        emailBody += '<tr><td><b>AUM</b></td><td>' + aum + '</td></tr>';
        emailBody += '<tr><td><b>SIP Amount</b></td><td>' + sip + '</td></tr>';
        emailBody += '<tr><td><b>Investment Type</b></td><td>' + invType + '</td></tr>';
        emailBody += '<tr><td><b>Investment Amount</b></td><td>' + invAmt + '</td></tr>';
        emailBody += '<tr><td><b>Proposal Comment</b></td><td>' + proposal + '</td></tr>';
        emailBody += '<tr><td><b>Probability (%)</b></td><td>' + prob + '</td></tr>';
        emailBody += '</table><br/>';

        emailBody += 'You can view the opportunity here: <a href="' + baseUrl + '/lightning/r/Opportunity/' + opp.Id + '/view">View Opportunity</a><br/><br/>';
       
                emailBody += 'You can view the opportunity here: <a href="' + baseUrl + '/lightning/r/Opportunity/' + opp.Id + '/view">View Opportunity</a><br/><br/>';

        
        emailBody += 'Thanks & Regards,<br/><b>WMG Team</b>';

        return emailBody;
    }
}