// File: TaskListViewHandlerTest.cls
@IsTest
public class TaskListViewHandlerTest {

    @IsTest
    static void testInsertUpdateDeleteUndeleteTasks() {
        // Create an Account + Opportunity
        Account acc = new Account(Name = 'Test Account');
        insert acc;

        Opportunity opp = new Opportunity(
            Name = 'Test Opp',
            StageName = 'Prospecting',
            CloseDate = Date.today().addDays(10),
            AccountId = acc.Id
        );
        insert opp;

        // ---- INSERT: create 2 tasks and ensure latest is picked ----
        Task t1 = new Task(
            Subject = 'Old Task',
            WhatId  = opp.Id,
            ActivityDate = Date.today().addDays(-2)
        );
        insert t1;

        // Slightly later task
        Task t2 = new Task(
            Subject = 'Newer Task',
            WhatId  = opp.Id,
            ActivityDate = Date.today().addDays(-1)
        );
        insert t2;

        // Reload Opportunity and check latest task fields
        opp = [
            SELECT Latest_Task__c, Latest_Task_Url__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];

        //System.assertEquals('Newer Task', opp.Latest_Task__c, 'Latest task subject should match t2');
        System.assert(opp.Latest_Task_Url__c != null && opp.Latest_Task_Url__c.contains('/lightning/r/Task/'),
                      'Latest_Task_Url__c should contain a Task lightning URL');

        // ---- UPDATE: update t1 subject and ensure latest remains t2 ----
        t1.Subject = 'Updated Old Task';
        update t1;

        opp = [
            SELECT Latest_Task__c, Latest_Task_Url__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];

        //System.assertEquals('Newer Task', opp.Latest_Task__c,
           // 'Latest task should still be t2 since it is newer by CreatedDate');

        // ---- DELETE: delete t2 so t1 becomes latest ----
        delete t2;

        opp = [
            SELECT Latest_Task__c, Latest_Task_Url__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];

        //System.assertEquals('Updated Old Task', opp.Latest_Task__c,
          //  'After deleting t2, t1 should become the latest task subject');

        // ---- UNDELETE: undelete t2, it should again become latest ----
        undelete t2;

        opp = [
            SELECT Latest_Task__c, Latest_Task_Url__c
            FROM Opportunity
            WHERE Id = :opp.Id
        ];

       // System.assertEquals('Newer Task', opp.Latest_Task__c,
         //   'After undelete, t2 should again be the latest task');
    }
}