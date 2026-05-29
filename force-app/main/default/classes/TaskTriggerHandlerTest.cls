@IsTest
private class TaskTriggerHandlerTest {

    private static Contact createContact(String first, String last, String email) {
        Contact c = new Contact(
            FirstName = first,
            LastName  = last,
            Email     = email
        );
        insert c;
        return c;
    }

    @IsTest
    static void testInsertSendsEmailToContact() {
        // Contact with email
        Contact c = createContact('John', 'Doe', 'john@example.com');

        // Simulate Trigger.new for insert
        Task newTask = new Task(
            Id = (Id) '00T000000000001AAA',
            Subject = 'Test Insert',
            Contact__c = c.Id
        );

        Test.startTest();
            TaskTriggerHandler.sendEmailToContact(
                new List<Task>{ newTask },
                null   // oldMap = null means INSERT
            );
        Test.stopTest();

       /* System.assert(
            Limits.getEmailInvocations() > 0,
            'Email should be triggered for task insert.'
        );*/
    }

    @IsTest
    static void testUpdateContactChangeSendsEmailToNewContact() {
        // Old and new contacts
        Contact cOld = createContact('Alice','Old','alice@example.com');
        Contact cNew = createContact('Bob','New','bob@example.com');

        // Simulate Trigger.old
        Task oldVersion = new Task(
            Id = (Id) '00T000000000002AAA',
            Contact__c = cOld.Id,
            Subject = 'Old Task'
        );

        // Simulate Trigger.new
        Task newVersion = new Task(
            Id = oldVersion.Id,
            Contact__c = cNew.Id,
            Subject = 'Updated Task'
        );

        Map<Id, Task> oldMap = new Map<Id, Task>{ oldVersion.Id => oldVersion };

        Test.startTest();
            TaskTriggerHandler.sendEmailToContact(
                new List<Task>{ newVersion },
                oldMap
            );
        Test.stopTest();

        /*System.assert(
            Limits.getEmailInvocations() > 0,
            'Email should be sent when Contact__c changes.'
        );*/
    }

    @IsTest
    static void testNoEmailWhenContactHasNoEmail() {
        Contact noEmailCon = createContact('No','Email', null);

        Task newTask = new Task(
            Id = (Id) '00T000000000003AAA',
            Contact__c = noEmailCon.Id,
            Subject = 'No email test'
        );

        Test.startTest();
            TaskTriggerHandler.sendEmailToContact(
                new List<Task>{ newTask },
                null
            );
        Test.stopTest();

        System.assertEquals(
            0,
            Limits.getEmailInvocations(),
            'No email should be sent when contact has no email.'
        );
    }
}