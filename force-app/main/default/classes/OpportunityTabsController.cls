public with sharing class OpportunityTabsController {
    private static final String DATE_FIELD = 'CreatedDate';

    private static String toSoqlDateTimeLiteral(DateTime dt) {
        if (dt == null) return null;
        return '\'' + dt.formatGmt('yyyy-MM-dd\'T\'HH:mm:ss\'Z\'') + '\'';
    }

    @AuraEnabled(cacheable=true)
    public static Map<String, Integer> getCounts(Date startDate, Date endDate, String stageName) {
        DateTime startDt = (startDate != null) ? DateTime.newInstance(startDate.year(), startDate.month(), startDate.day(), 0,0,0) : null;
        DateTime endDt   = (endDate != null)   ? DateTime.newInstance(endDate.year(),   endDate.month(),   endDate.day(), 23,59,59) : null;

        String baseFilter = ' WHERE StageName IN (\'Closed Won\', \'Closed Lost\')';
        // optional stage filter
        if (!String.isBlank(stageName)) {
            baseFilter += ' AND StageName = \'' + String.escapeSingleQuotes(stageName) + '\'';
        }

        String dateWhere = '';
        if (startDt != null && endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt) +
                        ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        } else if (startDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt);
        } else if (endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        }

        Map<String,Integer> counts = new Map<String,Integer>();
        counts.put('wealth',    Database.countQuery('SELECT COUNT() FROM Opportunity' + baseFilter + ' AND RecordType.DeveloperName = \'WMG_Wealth\' '    + dateWhere));
        counts.put('broking',   Database.countQuery('SELECT COUNT() FROM Opportunity' + baseFilter + ' AND RecordType.DeveloperName = \'WMG_Broking\' '   + dateWhere));
        counts.put('insurance', Database.countQuery('SELECT COUNT() FROM Opportunity' + baseFilter + ' AND RecordType.DeveloperName = \'WMG_Insurance\' ' + dateWhere));
        counts.put('foundation',Database.countQuery('SELECT COUNT() FROM Opportunity' + baseFilter + ' AND RecordType.DeveloperName = \'WMG_Foundation\'' + dateWhere));
        counts.put('elite',     Database.countQuery('SELECT COUNT() FROM Opportunity' + baseFilter + ' AND RecordType.DeveloperName = \'WMG_Elite\' '    + dateWhere));

        return counts;
    }

    @AuraEnabled
    public static List<sObject> getOpportunities(String tabKey, Date startDate, Date endDate, List<String> fieldList, Integer limitSize, Integer offsetSize, String stageName) {
        if (String.isBlank(tabKey)) throw new AuraHandledException('tabKey required');

        DateTime startDt = (startDate != null) ? DateTime.newInstance(startDate.year(), startDate.month(), startDate.day(), 0,0,0) : null;
        DateTime endDt   = (endDate   != null) ? DateTime.newInstance(endDate.year(),   endDate.month(),   endDate.day(),   23,59,59) : null;

        if (fieldList == null || fieldList.isEmpty()) {
            fieldList = new List<String>{'Id','Name','Account.Name','StageName','Type','Amount','CloseDate','RecordType.DeveloperName','Investment_Type__c','SIP__c','CreatedDate'};
        }

        String baseFilter = ' WHERE StageName NOT IN (\'Closed Won\', \'Closed Lost\')';
        // optional stage filter
        if (!String.isBlank(stageName)) {
            baseFilter += ' AND StageName = \'' + String.escapeSingleQuotes(stageName) + '\'';
        }

        String dateWhere = '';
        if (startDt != null && endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt) +
                        ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        } else if (startDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' >= ' + toSoqlDateTimeLiteral(startDt);
        } else if (endDt != null) {
            dateWhere = ' AND ' + DATE_FIELD + ' <= ' + toSoqlDateTimeLiteral(endDt);
        }

        String rtFilter = '';
        if (tabKey == 'wealth') {
            rtFilter = ' AND RecordType.DeveloperName = \'WMG_Wealth\' ';
        } else if (tabKey == 'broking') {
            rtFilter = ' AND RecordType.DeveloperName = \'WMG_Broking\' ';
        } else if (tabKey == 'insurance') {
            rtFilter = ' AND RecordType.DeveloperName = \'WMG_Insurance\' ';
        } else if (tabKey == 'foundation') {
            rtFilter = ' AND RecordType.DeveloperName = \'WMG_Foundation\' ';
        } else if (tabKey == 'elite') {
            rtFilter = ' AND RecordType.DeveloperName = \'WMG_Elite\' ';
        } else {
            throw new AuraHandledException('Unknown tabKey: ' + tabKey);
        }

        // Enforce FLS
        List<String> allowedFields = new List<String>();
        for (String f : fieldList) {
            if (f == null) continue;
            if (f.contains('.')) {
                List<String> parts = f.split('\\.');
                String topField = parts[0];
                if (Schema.sObjectType.Opportunity.fields.getMap().containsKey(topField) &&
                    Schema.sObjectType.Opportunity.fields.getMap().get(topField).getDescribe().isAccessible()) {
                    if (f == 'Account.Name') {
                        if (Schema.sObjectType.Account.fields.getMap().containsKey('Name') &&
                            Schema.sObjectType.Account.fields.getMap().get('Name').getDescribe().isAccessible()) {
                            allowedFields.add(f);
                        }
                    } else {
                        allowedFields.add(f);
                    }
                }
            } else {
                if (Schema.sObjectType.Opportunity.fields.getMap().containsKey(f) &&
                    Schema.sObjectType.Opportunity.fields.getMap().get(f).getDescribe().isAccessible()) {
                    allowedFields.add(f);
                }
            }
        }

        if (allowedFields.isEmpty()) throw new AuraHandledException('No accessible fields in request');

        String finalSelect = String.join(allowedFields, ',');
        String limitClause = (limitSize != null && limitSize > 0) ? ' LIMIT ' + String.valueOf(limitSize) : '';
        String offsetClause = (offsetSize != null && offsetSize > 0) ? ' OFFSET ' + String.valueOf(offsetSize) : '';

        String finalSoql = 'SELECT ' + finalSelect + ' FROM Opportunity' + baseFilter + rtFilter + dateWhere + ' ORDER BY CreatedDate DESC' + limitClause + offsetClause;

        return Database.query(finalSoql);
    }
}