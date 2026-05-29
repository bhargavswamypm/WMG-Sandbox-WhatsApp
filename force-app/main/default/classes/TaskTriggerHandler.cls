public class TaskTriggerHandler {
public static void sendEmailToContact(List<Task> newList, Map<Id, Task> oldMap) {
        Set<Id> contactIds = new Set<Id>();

        for (Task t : newList) {
            if (oldMap == null && t.Contact__c != null) {
                contactIds.add(t.Contact__c);
            }

            if (oldMap != null) {
                Task oldT = oldMap.get(t.Id);


                if (t.Contact__c != oldT.Contact__c && t.Contact__c != null) {
                    contactIds.add(t.Contact__c);
                }
            }
        }

        if (contactIds.isEmpty()) {
            return;
        }

     
        Map<Id, Contact> contactMap = new Map<Id, Contact>(
            [SELECT Id, Email, FirstName,LastName FROM Contact WHERE Id IN :contactIds AND Email != null]
        );

        List<Messaging.SingleEmailMessage> emailList = new List<Messaging.SingleEmailMessage>();

        for (Task t : newList) {
            Contact con = contactMap.get(t.Contact__c);
            if (con != null) {

                Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
                mail.setToAddresses(new String[] { con.Email });
                mail.setSubject('Task Notification');

                String body = 'Hi ' + con.LastName + ',\n\n' +
                              'A task has been assigned to you.\n\n' +
                              'Task Subject: ' + (t.Subject != null ? t.Subject : 'No Subject') + '\n' +
                              'Comments: ' + (t.Description != null ? t.Description : 'No Description') + '\n\n' +
                              'Thanks,\nSalesforce Team';

                mail.setPlainTextBody(body);
                mail.setSaveAsActivity(false);

                emailList.add(mail);
            }
        }

        if (!emailList.isEmpty()) {
            Messaging.sendEmail(emailList);
        }
    }

}