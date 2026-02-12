===============
POSTGRESQL TASK
===============

Use: postgresql database 14 or newer

Schema
======

Write an sql script which would create the database schema described below. Create necessary table constraints.

Table ``domain`` representing fully qualified domain name registrations life time. Besides domain name, it holds timestamps when domain name was registered and unregistered (deleted). Records of the given domain name cannot overlap in time (there can only be one record for any given domain name which has not yet been marked as unregistered).

Between 0 and N DNS records can be assigned to a domain.

There are many types of DNS records which can belong to a domain. In the design, cover the following types:
  - ``A`` - IPv4 address
  - ``AAAA`` - IPv6 address
  - ``CNAME`` - Canonical name record pointing from an alias domain to a "canonical" domain, used to gather A and/or AAAA from destination domain.
  - ``SSHFP`` - Secure Shell fingerprint record

If the domain has an assigned DNS record of A or AAAA type, it must not be possible to add a CNAME for the same Name attribute value. DB model should contain history of DNS records changes.


Implement as much as you can. If you think that some part of the task cannot be implemented, explain it in your solution.

Propose (not necessarily implement) other possible constraints and enhancements which could be created that have not been explicitly mentioned in the task description.


Queries
=======

Write a ``SELECT`` query/queries which will return all DNS records (and all their attributes) belonging to the given domain and history timestamp.

If needed, insert some testing data.
