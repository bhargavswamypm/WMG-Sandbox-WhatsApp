public with sharing class SendBulkAccountEmailsInvoker {

    @InvocableMethod(label='Send Bulk Account Emails')
    public static void sendEmails(List<EmailRequest> requests) {

        EmailRequest req = requests[0];

        List<Id> accountIds = new List<Id>();
        for (Account acc : [
            SELECT Id
            FROM Account
            WHERE RecordTypeId = :req.recordTypeId
            AND Email__c != NULL
        ]) {
            accountIds.add(acc.Id);
        }

        if (!accountIds.isEmpty()) {
            System.enqueueJob(
                new SendBulkAccountEmailsQueueable(
                    accountIds,
                    req.emailTemplateId,
                    req.attachmentDocumentIds,
                    req.orgWideEmailAddressId // STRING from Flow
                )
            );
        }
    }

    public class EmailRequest {
        @InvocableVariable(required=true)
        public Id recordTypeId;

        @InvocableVariable(required=true)
        public Id emailTemplateId;

        @InvocableVariable
        public List<Id> attachmentDocumentIds;

        @InvocableVariable(label='Select From Email Address')
        public String orgWideEmailAddressId; // EMAIL STRING
    }
}